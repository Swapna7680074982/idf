package com.azista.idf

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val LOCATION_CHANNEL = "com.azista.idf/location"
        private const val LOCATION_PERMISSION_REQUEST_CODE = 4021
    }

    private var pendingLocationResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "getCurrentLocation") {
                    handleGetCurrentLocation(result)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun hasLocationPermission(): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    private fun handleGetCurrentLocation(result: MethodChannel.Result) {
        if (pendingLocationResult != null) {
            result.error("LOCATION_BUSY", "A location request is already in progress.", null)
            return
        }

        if (!hasLocationPermission()) {
            pendingLocationResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION
                ),
                LOCATION_PERMISSION_REQUEST_CODE
            )
            return
        }

        fetchLocation(result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == LOCATION_PERMISSION_REQUEST_CODE) {
            val result = pendingLocationResult
            pendingLocationResult = null
            if (result != null) {
                if (hasLocationPermission()) {
                    fetchLocation(result)
                } else {
                    result.error(
                        "PERMISSION_DENIED",
                        "Location permission was denied. Please enable location access in Settings.",
                        null
                    )
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun fetchLocation(result: MethodChannel.Result) {
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (locationManager == null) {
            result.error("LOCATION_UNAVAILABLE", "Location service is unavailable.", null)
            return
        }

        val gpsEnabled = try {
            locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)
        } catch (_: Exception) {
            false
        }
        val networkEnabled = try {
            locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        } catch (_: Exception) {
            false
        }

        if (!gpsEnabled && !networkEnabled) {
            result.error(
                "LOCATION_SERVICES_DISABLED",
                "Location services (GPS) are turned off. Please enable GPS and try again.",
                null
            )
            return
        }

        val bestLastKnown = getBestLastKnownLocation(locationManager)
        if (bestLastKnown != null) {
            val ageMs = System.currentTimeMillis() - bestLastKnown.time
            if (ageMs in 0..60_000) {
                result.success(locationToMap(bestLastKnown))
                return
            }
        }

        var completed = false
        val timeoutCancellation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            CancellationSignal()
        } else {
            null
        }
        var legacyListener: LocationListener? = null

        fun finishWithLocation(loc: Location) {
            if (completed) return
            completed = true
            mainHandler.removeCallbacksAndMessages(null)
            legacyListener?.let {
                try {
                    locationManager.removeUpdates(it)
                } catch (_: Exception) {}
            }
            result.success(locationToMap(loc))
        }

        fun finishWithFallbackOrError(errorMsg: String) {
            if (completed) return
            completed = true
            mainHandler.removeCallbacksAndMessages(null)
            legacyListener?.let {
                try {
                    locationManager.removeUpdates(it)
                } catch (_: Exception) {}
            }
            val fallback = bestLastKnown ?: getBestLastKnownLocation(locationManager)
            if (fallback != null) {
                result.success(locationToMap(fallback))
            } else {
                result.error("LOCATION_TIMEOUT", errorMsg, null)
            }
        }

        val provider = when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                locationManager.hasProvider(LocationManager.FUSED_PROVIDER) ->
                LocationManager.FUSED_PROVIDER
            gpsEnabled -> LocationManager.GPS_PROVIDER
            else -> LocationManager.NETWORK_PROVIDER
        }

        mainHandler.postDelayed({
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                timeoutCancellation?.cancel()
            }
            finishWithFallbackOrError("Could not acquire current GPS fix. Please try again outdoors.")
        }, 8000)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                locationManager.getCurrentLocation(
                    provider,
                    timeoutCancellation,
                    mainExecutor
                ) { location ->
                    if (location != null) {
                        finishWithLocation(location)
                    } else if (networkEnabled && provider != LocationManager.NETWORK_PROVIDER) {
                        try {
                            locationManager.getCurrentLocation(
                                LocationManager.NETWORK_PROVIDER,
                                null,
                                mainExecutor
                            ) { netLoc ->
                                if (netLoc != null) {
                                    finishWithLocation(netLoc)
                                } else {
                                    finishWithFallbackOrError("Unable to determine current location.")
                                }
                            }
                        } catch (_: Exception) {
                            finishWithFallbackOrError("Unable to determine current location.")
                        }
                    } else {
                        finishWithFallbackOrError("Unable to determine current location.")
                    }
                }
                if (networkEnabled && provider == LocationManager.GPS_PROVIDER) {
                    mainHandler.postDelayed({
                        if (!completed) {
                            try {
                                locationManager.getCurrentLocation(
                                    LocationManager.NETWORK_PROVIDER,
                                    null,
                                    mainExecutor
                                ) { netLoc ->
                                    if (netLoc != null) {
                                        finishWithLocation(netLoc)
                                    }
                                }
                            } catch (_: Exception) {}
                        }
                    }, 3000)
                }
            } catch (e: Exception) {
                finishWithFallbackOrError("Location error: ${e.message}")
            }
        } else {
            @Suppress("DEPRECATION")
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    finishWithLocation(location)
                }

                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            legacyListener = listener
            try {
                if (gpsEnabled) {
                    locationManager.requestLocationUpdates(
                        LocationManager.GPS_PROVIDER,
                        0L,
                        0f,
                        listener,
                        Looper.getMainLooper()
                    )
                }
                if (networkEnabled) {
                    locationManager.requestLocationUpdates(
                        LocationManager.NETWORK_PROVIDER,
                        0L,
                        0f,
                        listener,
                        Looper.getMainLooper()
                    )
                }
            } catch (e: Exception) {
                finishWithFallbackOrError("Location error: ${e.message}")
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun getBestLastKnownLocation(locationManager: LocationManager): Location? {
        val providers = locationManager.getProviders(true)
        var best: Location? = null
        for (p in providers) {
            val l = try {
                locationManager.getLastKnownLocation(p)
            } catch (_: Exception) {
                null
            } ?: continue
            if (best == null || l.time > best.time) {
                best = l
            }
        }
        return best
    }

    private fun locationToMap(location: Location): Map<String, Any> {
        return mapOf(
            "latitude" to location.latitude,
            "longitude" to location.longitude,
            "accuracy" to location.accuracy.toDouble(),
            "timestamp" to location.time
        )
    }
}
