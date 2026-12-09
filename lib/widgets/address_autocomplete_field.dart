import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme.dart';
import '../services/location_photo_service.dart';

class AddressAutocompleteField extends StatefulWidget {
  final String initialAddress;
  final String label;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final void Function(String address, double? latitude, double? longitude)?
      onPlaceSelected;

  const AddressAutocompleteField({
    super.key,
    this.initialAddress = '',
    this.label = 'Address (Manual Entry)',
    this.hintText = 'Search address on Google Maps...',
    this.onChanged,
    this.onPlaceSelected,
  });

  @override
  State<AddressAutocompleteField> createState() =>
      _AddressAutocompleteFieldState();
}

class _AddressAutocompleteFieldState extends State<AddressAutocompleteField> {
  late final TextEditingController _controller;
  Timer? _debounce;
  int _searchSeq = 0;
  bool _isSearching = false;
  bool _isResolvingPlace = false;
  bool _suppressNextSearch = false;
  List<PlaceSuggestion> _suggestions = [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialAddress);
  }

  @override
  void didUpdateWidget(covariant AddressAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialAddress != widget.initialAddress &&
        widget.initialAddress != _controller.text) {
      _suppressNextSearch = true;
      _controller.text = widget.initialAddress;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String val) {
    widget.onChanged?.call(val);
    if (_suppressNextSearch) {
      _suppressNextSearch = false;
      return;
    }

    _debounce?.cancel();
    final trimmed = val.trim();
    if (trimmed.length < 2) {
      if (_suggestions.isNotEmpty || _isSearching) {
        setState(() {
          _suggestions = [];
          _isSearching = false;
        });
      }
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 380), () async {
      final seq = ++_searchSeq;
      if (mounted) {
        setState(() => _isSearching = true);
      }
      final results =
          await LocationPhotoService.fetchAddressSuggestions(trimmed);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _isSearching = false;
        _suggestions = results;
      });
    });
  }

  Future<void> _selectSuggestion(PlaceSuggestion s) async {
    _debounce?.cancel();
    ++_searchSeq;
    _suppressNextSearch = true;
    _controller.text = s.description;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: s.description.length),
    );
    setState(() {
      _suggestions = [];
      _isSearching = false;
      _isResolvingPlace = true;
    });
    widget.onChanged?.call(s.description);

    final details = await LocationPhotoService.getPlaceDetails(s);
    if (!mounted) return;
    setState(() => _isResolvingPlace = false);

    final finalAddress =
        (details != null && details.formattedAddress.isNotEmpty)
            ? details.formattedAddress
            : s.description;

    if (finalAddress != _controller.text) {
      _suppressNextSearch = true;
      _controller.text = finalAddress;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: finalAddress.length),
      );
      widget.onChanged?.call(finalAddress);
    }

    widget.onPlaceSelected?.call(
      finalAddress,
      details?.latitude ?? s.latitude,
      details?.longitude ?? s.longitude,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          onChanged: _onTextChanged,
          textCapitalization: TextCapitalization.sentences,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            color: const Color(0xFF0F172A),
          ),
          decoration: InputDecoration(
            hintText: widget.hintText,
            hintStyle: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF94A3B8),
            ),
            prefixIcon: const Icon(
              Icons.place_outlined,
              size: 18,
              color: AppColors.primaryBlue,
            ),
            suffixIcon: (_isSearching || _isResolvingPlace)
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  )
                : (_controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: Color(0xFF64748B),
                        ),
                        onPressed: () {
                          _debounce?.cancel();
                          ++_searchSeq;
                          _controller.clear();
                          setState(() {
                            _suggestions = [];
                            _isSearching = false;
                          });
                          widget.onChanged?.call('');
                          widget.onPlaceSelected?.call('', null, null);
                        },
                      )
                    : null),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(
                color: AppColors.primaryBlue,
                width: 1.4,
              ),
            ),
          ),
        ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 210),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(16),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        color: Color(0xFFF1F5F9),
                      ),
                      itemBuilder: (ctx, idx) {
                        final item = _suggestions[idx];
                        return InkWell(
                          onTap: () => _selectSuggestion(item),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.location_on_outlined,
                                    size: 16,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.mainText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF0F172A),
                                        ),
                                      ),
                                      if (item.secondaryText.isNotEmpty)
                                        Text(
                                          item.secondaryText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.inter(
                                            fontSize: 10.5,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    color: const Color(0xFFF8FAFC),
                    child: Text(
                      'Address suggestions • Google Maps',
                      textAlign: TextAlign.end,
                      style: GoogleFonts.inter(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
