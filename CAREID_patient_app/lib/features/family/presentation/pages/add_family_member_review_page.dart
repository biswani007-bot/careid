import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../../features/records/data/health_records_service.dart';

/// Page 42: Add Family Member – Review (Figma node 20:19238)
/// Fully connected family member creation & invitation workflow
class AddFamilyMemberReviewPage extends StatefulWidget {
  const AddFamilyMemberReviewPage({super.key});

  @override
  State<AddFamilyMemberReviewPage> createState() => _AddFamilyMemberReviewPageState();
}

class _AddFamilyMemberReviewPageState extends State<AddFamilyMemberReviewPage> {
  bool _consentCertified = true;
  bool _isSending = false;
  bool _isCreating = false;

  int _parseDurationMonths(String? raw) {
    if (raw == null || raw.isEmpty) return 12;
    final match = RegExp(r'(\d+)').firstMatch(raw);
    final parsed = match != null ? int.tryParse(match.group(1) ?? '') : null;
    return (parsed != null && parsed > 0) ? parsed : 12;
  }

  void _onSendInvitation(Map<String, dynamic> data) async {
    if (_isSending || _isCreating) return;
    if (!_consentCertified) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please certify HIPAA authorization before proceeding.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSending = true);

    final rawPhone = data['phone']?.toString().replaceAll(RegExp(r'[^\d+]'), '') ?? '';
    final phone = rawPhone.startsWith('+') ? rawPhone : (rawPhone.isNotEmpty ? '+$rawPhone' : '+16505550005');
    final relationship = data['relationship']?.toString() ?? 'Family Member';
    final name = data['name']?.toString() ?? 'Family Member';

    String relType = 'OTHER';
    final relLower = relationship.toLowerCase();
    if (relLower.contains('sister') || relLower.contains('brother') || relLower.contains('sibling')) {
      relType = 'SIBLING';
    } else if (relLower.contains('spouse') || relLower.contains('partner') || relLower.contains('wife') || relLower.contains('husband')) {
      relType = 'SPOUSE';
    } else if (relLower.contains('child') || relLower.contains('son') || relLower.contains('daughter')) {
      relType = 'CHILD';
    } else if (relLower.contains('parent') || relLower.contains('mother') || relLower.contains('father')) {
      relType = 'PARENT';
    }

    final int durationMonths = _parseDurationMonths(data['duration']?.toString());
    final permissionsPayload = <String, dynamic>{
      'medicalRecords': data['shareMedical'] ?? true,
      'dentalRecords': data['shareDental'] ?? true,
      'visionRecords': data['shareVision'] ?? false,
      'emergencyContact': data['shareEmergency'] ?? true,
      'temporaryAccess': data['temporaryAccess'] ?? false,
      'durationMonths': durationMonths,
    };

    final res = await FamilyService.instance.createInvitation(
      phone: phone,
      relationship: relationship,
      inviteeName: name,
      relationshipType: relType,
      permissions: permissionsPayload,
    );

    if (!res.isSuccess) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? 'Failed to send family invitation on server'),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    AppDataSyncManager.instance.notifyFamilyUpdated();

    if (mounted) {
      setState(() => _isSending = false);
      Navigator.of(context).pushNamed(
        AppRoutes.invitationSent,
        arguments: data,
      );
    }
  }

  void _onAddFamilyMemberDirect(Map<String, dynamic> data) async {
    if (_isSending || _isCreating) return;
    if (!_consentCertified) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please certify HIPAA authorization before proceeding.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isCreating = true);

    final String fullName = (data['name']?.toString() ?? '').trim();
    final String rawPhone = data['phone']?.toString().replaceAll(RegExp(r'[^\d+]'), '') ?? '';
    final String? phone = rawPhone.isNotEmpty
        ? (rawPhone.startsWith('+') ? rawPhone : '+$rawPhone')
        : null;
    final String relationship = data['relationship']?.toString() ?? 'Other';
    final String? dob = (data['dob']?.toString() ?? '').trim().isNotEmpty ? data['dob']?.toString() : null;
    final String? notes = data['notes']?.toString();

    String relType = 'OTHER';
    final relLower = relationship.toLowerCase();
    if (relLower.contains('sister') || relLower.contains('brother') || relLower.contains('sibling')) {
      relType = 'SIBLING';
    } else if (relLower.contains('spouse') || relLower.contains('partner') || relLower.contains('wife') || relLower.contains('husband')) {
      relType = 'SPOUSE';
    } else if (relLower.contains('child') || relLower.contains('son') || relLower.contains('daughter')) {
      relType = 'CHILD';
    } else if (relLower.contains('parent') || relLower.contains('mother') || relLower.contains('father')) {
      relType = 'PARENT';
    } else if (relLower.contains('caregiver')) {
      relType = 'CAREGIVER';
    }

    final bool isGuardian = relType == 'PARENT';
    final bool isDependent = relType == 'CHILD';

    // Create the family member before uploading; the booking account is not the subject.
    final docBytes = data['documentBytes'];
    final docName = data['document']?.toString();
    final hasDocument = docBytes is Uint8List && docName != null && docName.isNotEmpty;

    final photoBytes = data['photoBytes'];
    final photoName = data['photoName']?.toString();
    final photoMime = data['photoMime']?.toString();
    final hasPhoto = photoBytes is Uint8List &&
        photoBytes.isNotEmpty &&
        photoName != null &&
        photoName.isNotEmpty;

    final String memberPhone = (phone != null && phone.isNotEmpty) ? phone : '+16505550005';
    final List<String> notesParts = [];
    if (notes != null && notes.isNotEmpty) notesParts.add(notes);
    if (dob != null && dob.isNotEmpty) notesParts.add('DOB: $dob');
    final String? combinedNotes = notesParts.isNotEmpty ? notesParts.join(' | ') : null;

    // Step 2: Create family member record on backend
    final res = await FamilyService.instance.createFamilyMember(
      fullName: fullName.isNotEmpty ? fullName : 'Family Member',
      relationship: relationship,
      phone: memberPhone,
      isGuardian: isGuardian,
      isDependent: isDependent,
      relationshipType: relType,
      notes: combinedNotes,
    );

    if (!res.isSuccess) {
      if (mounted) {
        setState(() => _isCreating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? 'Failed to add family member'),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // Step 3: Grant permissions / consents to the created member
    final dynamic memberData = res.data;
    String? memberId;
    if (memberData is Map) {
      memberId = memberData['id']?.toString() ?? memberData['data']?['id']?.toString();
    }

    var documentSaved = !hasDocument;
    var photoSaved = !hasPhoto;
    String? photoErrorMessage;
    if (memberId != null && memberId.isNotEmpty) {
      if (hasPhoto) {
        try {
          final uploadedPhoto = await FamilyService.instance.uploadMemberPhoto(
            memberId,
            fileBytes: photoBytes,
            filename: photoName,
            mimeType: photoMime,
          );
          photoSaved = uploadedPhoto.isSuccess;
          if (!uploadedPhoto.isSuccess) {
            photoErrorMessage = uploadedPhoto.errorMessage ?? 'Profile photo upload failed.';
          }
        } catch (e) {
          photoSaved = false;
          photoErrorMessage = 'Profile photo upload failed: $e';
        }
      }
      if (hasDocument) {
        try {
          final uploaded = await HealthRecordsService.instance.uploadRecordDirect(
            title: 'Family Supporting Document - $fullName',
            fileBytes: docBytes,
            fileName: docName,
            category: 'GENERAL_MEDICAL',
            recordType: 'Family Supporting Document',
            mimeType: data['documentMime']?.toString(),
            familyMemberId: memberId,
          );
          documentSaved = uploaded.isSuccess;
        } catch (_) {
          documentSaved = false;
        }
      }
      String? expiresAt;
      if (data['temporaryAccess'] == true) {
        final durStr = (data['duration'] ?? '12 months').toString().toLowerCase();
        int days = 365;
        if (durStr.contains('30 day') || durStr.contains('1 month')) {
          days = 30;
        } else if (durStr.contains('3 month')) {
          days = 90;
        } else if (durStr.contains('6 month')) {
          days = 180;
        } else if (durStr.contains('12 month') || durStr.contains('1 year')) {
          days = 365;
        } else if (durStr.contains('24 month') || durStr.contains('2 year')) {
          days = 730;
        }
        expiresAt = DateTime.now().add(Duration(days: days)).toIso8601String().split('T').first;
      }

      final bool shareMedical = data['shareMedical'] ?? true;
      final bool shareDental = data['shareDental'] ?? true;
      final bool shareVision = data['shareVision'] ?? false;
      final bool shareEmergency = data['shareEmergency'] ?? true;

      if (shareMedical) {
        await FamilyService.instance.grantConsent(
          familyMemberId: memberId,
          category: 'MEDICAL_RECORDS',
          expiresAt: expiresAt,
          notes: 'Medical records sharing',
        );
      }

      if (shareDental) {
        await FamilyService.instance.grantConsent(
          familyMemberId: memberId,
          category: 'DENTAL_RECORDS',
          expiresAt: expiresAt,
          notes: 'Dental records sharing',
        );
      }

      if (shareVision) {
        await FamilyService.instance.grantConsent(
          familyMemberId: memberId,
          category: 'VISION_RECORDS',
          expiresAt: expiresAt,
          notes: 'Vision records sharing',
        );
      }

      if (shareEmergency) {
        await FamilyService.instance.grantConsent(
          familyMemberId: memberId,
          category: 'EMERGENCY_ACCESS',
          expiresAt: expiresAt,
          notes: 'Emergency medical access',
        );
      }

      // Also register health card access
      await FamilyService.instance.grantConsent(
        familyMemberId: memberId,
        category: 'HEALTH_CARD',
        expiresAt: expiresAt,
        notes: 'Smart Health Card viewer access',
      );
    }

    AppDataSyncManager.instance.notifyFamilyUpdated();

    if (mounted) {
      setState(() => _isCreating = false);
      if (memberId != null && memberId.isNotEmpty && !photoSaved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$fullName was created, but only the profile photo upload failed (${photoErrorMessage ?? 'error'}). Retry from Edit Family Member.',
              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.editFamilyMember,
          (route) => route.isFirst || route.settings.name == AppRoutes.familyMemberList || route.settings.name == AppRoutes.familyDashboard,
          arguments: {
            'id': memberId,
            'familyMemberId': memberId,
            'fullName': fullName.isNotEmpty ? fullName : 'Family Member',
            'relationship': relationship,
            'phone': memberPhone,
            'notes': combinedNotes,
            'photoUrl': null,
          },
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            documentSaved ? '$fullName added to Family Vault successfully' : '$fullName added, but the supporting document was not saved. Open the family profile to retry the document upload.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          backgroundColor: documentSaved ? const Color(0xFF006971) : const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.familyMemberList,
        (route) => route.isFirst || route.settings.name == AppRoutes.familyDashboard,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    final data = args is Map<String, dynamic> ? args : <String, dynamic>{};

    final String fullName = data['name'] ?? 'Family Member';
    final String firstName = fullName.split(' ').first;
    final String dob = data['dob'] ?? '';
    final String ssn = data['ssn'] ?? '';
    final String relationship = data['relationship'] ?? 'Family Member';
    final String phone = data['phone'] ?? '';
    final String email = data['email'] ?? '';
    final String? documentName = data['document']?.toString();
    final dynamic documentSize = data['documentSize'];

    final bool shareMedical = data['shareMedical'] ?? true;
    final bool shareDental = data['shareDental'] ?? true;
    final bool shareVision = data['shareVision'] ?? false;
    final bool shareEmergency = data['shareEmergency'] ?? true;
    final bool temporaryAccess = data['temporaryAccess'] ?? false;
    final String duration = data['duration'] ?? '12 months';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Progress Indicator (Step 3 of 3)
            _buildProgressIndicator(),

            const SizedBox(height: 24),

            // Review Introduction
            Text(
              'Review $firstName’s details',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Confirm member information and access rules before adding to your clinical vault.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF494552),
              ),
            ),

            const SizedBox(height: 24),

            Text(
              'MEMBER DETAILS',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: const Color(0xFF7A7583),
              ),
            ),
            const SizedBox(height: 12),

            // Card 1: Personal Details
            _buildReviewCard(
              icon: Icons.person_outline_rounded,
              title: 'Personal Details',
              onEdit: () {
                Navigator.of(context).pushReplacementNamed(
                  AppRoutes.addFamilyMemberForm,
                  arguments: data,
                );
              },
              content: Column(
                children: [
                  _buildDetailRow('Full name', fullName),
                  const SizedBox(height: 8),
                  _buildDetailRow('Date of birth', dob.isNotEmpty ? dob : 'Not specified'),
                  if (ssn.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow('Identity check', 'SSN ending $ssn'),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Card 2: Supporting Document
            _buildReviewCard(
              icon: Icons.attach_file_rounded,
              title: 'Supporting Document',
              onEdit: () {
                Navigator.of(context).pushReplacementNamed(
                  AppRoutes.addFamilyMemberForm,
                  arguments: data,
                );
              },
              content: documentName != null && documentName.isNotEmpty
                  ? Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD9FAFC),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.description_outlined,
                            size: 20,
                            color: Color(0xFF006971),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                documentName,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0B1C30),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (documentSize != null)
                                Text(
                                  documentSize is int
                                      ? '${(documentSize / 1024).toStringAsFixed(1)} KB'
                                      : documentSize.toString(),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    color: const Color(0xFF7A7583),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD9FAFC),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            'Attached',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF006971),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF7A7583)),
                        const SizedBox(width: 8),
                        Text(
                          'No document attached (optional)',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            color: const Color(0xFF7A7583),
                          ),
                        ),
                      ],
                    ),
            ),

            const SizedBox(height: 16),

            // Card 3: Relationship
            _buildReviewCard(
              icon: Icons.people_outline_rounded,
              title: 'Relationship',
              onEdit: () {
                Navigator.of(context).pushReplacementNamed(
                  AppRoutes.addFamilyMemberForm,
                  arguments: data,
                );
              },
              content: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Family relationship',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: const Color(0xFF7A7583),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      relationship,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Card 4: Contact
            _buildReviewCard(
              icon: Icons.contact_phone_outlined,
              title: 'Contact',
              onEdit: () {
                Navigator.of(context).pushReplacementNamed(
                  AppRoutes.addFamilyMemberForm,
                  arguments: data,
                );
              },
              content: Column(
                children: [
                  _buildDetailRow('Mobile Phone', phone.isNotEmpty ? phone : 'Not specified'),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow('Email', email),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Card 5: Access Permissions
            _buildReviewCard(
              icon: Icons.shield_outlined,
              title: 'Access Permissions',
              onEdit: () {
                Navigator.of(context).pushReplacementNamed(
                  AppRoutes.addFamilyMemberAccess,
                  arguments: data,
                );
              },
              content: Column(
                children: [
                  _buildAccessSummaryItem(Icons.menu_book_rounded, 'Medical Records', shareMedical),
                  const SizedBox(height: 8),
                  _buildAccessSummaryItem(Icons.description_outlined, 'Dental Records', shareDental),
                  const SizedBox(height: 8),
                  _buildAccessSummaryItem(Icons.remove_red_eye_outlined, 'Vision Records', shareVision),
                  const SizedBox(height: 8),
                  _buildAccessSummaryItem(Icons.emergency_outlined, 'Emergency Contact', shareEmergency),
                  const Divider(height: 20, color: Color(0x4DCBC4D4)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Temporary access',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF7A7583),
                        ),
                      ),
                      Text(
                        temporaryAccess ? 'Expires after $duration' : 'Ongoing Full Access',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: temporaryAccess ? const Color(0xFF006971) : const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Card 6: Consent Acknowledgement
            _buildReviewCard(
              icon: Icons.verified_user_outlined,
              title: 'Consent Acknowledgement',
              onEdit: () {},
              content: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _consentCertified,
                    onChanged: (v) => setState(() => _consentCertified = v ?? true),
                    activeColor: const Color(0xFF006971),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  Expanded(
                    child: Text(
                      'I certify that I have legal authorization to share and manage health data for this family member under HIPAA regulations.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: const Color(0xFF494552),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Dual Action CTA 1: Add Family Member (Direct persistence + permissions)
            Container(
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFF006971),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF006971).withValues(alpha: 0.25),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                ),
                onPressed: (_isSending || _isCreating) ? null : () => _onAddFamilyMemberDirect(data),
                child: _isCreating
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.person_add_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Add Family Member',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 12),

            // Dual Action CTA 2: Send Invitation (Invite via phone)
            Container(
              width: double.infinity,
              height: 54,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                ),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF28006D).withValues(alpha: 0.2),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                ),
                onPressed: (_isSending || _isCreating) ? null : () => _onSendInvitation(data),
                child: _isSending
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Send Invitation',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 2),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FF).withValues(alpha: 0.93),
          border: Border(
            bottom: BorderSide(
              color: Colors.black.withValues(alpha: 0.05),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(9999),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 18,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Add Family Member',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF28006D),
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Image.asset(
                        'assets/images/card_id_badge.png',
                        height: 18,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFE8DDFF), width: 2),
                    ),
                    child: ClipOval(
                      child: ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) => CareIDAvatarImage(
                          avatarUrl: DemoPatientProfileStore
                              .instance
                              .currentProfile
                              .avatarAsset,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgressIndicator() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Review & Confirm',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            ),
            Text(
              'Step 3 of 3',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF7A7583),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF006971),
            borderRadius: BorderRadius.circular(9999),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewCard({
    required IconData icon,
    required String title,
    required VoidCallback onEdit,
    required Widget content,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8DDFF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 18, color: const Color(0xFF28006D)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: onEdit,
                child: Row(
                  children: [
                    const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF006971)),
                    const SizedBox(width: 4),
                    Text(
                      'Edit',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF006971),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          content,
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF7A7583),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF0B1C30),
          ),
        ),
      ],
    );
  }

  Widget _buildAccessSummaryItem(IconData icon, String label, bool granted) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: granted ? const Color(0xFFD9FAFC) : const Color(0xFFEFF4FF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 14, color: granted ? const Color(0xFF006971) : const Color(0xFF7A7583)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: granted ? const Color(0xFF006971).withValues(alpha: 0.1) : const Color(0xFFEFF4FF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Text(
            granted ? 'View & share' : 'No access',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: granted ? const Color(0xFF006971) : const Color(0xFF7A7583),
            ),
          ),
        ),
      ],
    );
  }
}
