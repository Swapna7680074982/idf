import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/support_models.dart';
import '../../services/support_service.dart';
import '../../widgets/contact_us_email_card.dart';

class ContactSupportScreen extends StatefulWidget {
  const ContactSupportScreen({super.key});

  @override
  State<ContactSupportScreen> createState() => _ContactSupportScreenState();
}

class _ContactSupportScreenState extends State<ContactSupportScreen> {
  bool _isLoadingContact = true;
  SupportContactInfo _contactInfo = const SupportContactInfo();

  @override
  void initState() {
    super.initState();
    _fetchSupportContact();
  }

  Future<void> _fetchSupportContact() async {
    try {
      final info = await SupportService.getSupportContact();
      if (mounted) {
        setState(() {
          _contactInfo = info;
          _isLoadingContact = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingContact = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Contact Us',
          style: GoogleFonts.inter(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchSupportContact,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ContactUsEmailCard(
                  contact: _contactInfo,
                  isLoading: _isLoadingContact,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
