import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/network/api_client.dart';

/// Shared delete button for Medical, Vision, and Dental record cards.
/// Keeps existing card height/spacing while providing an accessible touch target.
class RecordCardDeleteButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isDeleting;

  const RecordCardDeleteButton({
    super.key,
    required this.onPressed,
    this.isDeleting = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isDeleting ? null : onPressed,
          borderRadius: BorderRadius.circular(8),
          child: Semantics(
            button: true,
            label: 'Delete record',
            child: Center(
              child: isDeleting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFBA1A1A),
                      ),
                    )
                  : const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: Color(0xFFBA1A1A),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the CareID record deletion confirmation dialog and executes [onConfirmDelete].
/// Returns `true` if the backend confirmed deletion, `false` otherwise.
Future<bool> confirmAndDeleteRecord({
  required BuildContext context,
  required Future<ApiResponse<dynamic>> Function() onConfirmDelete,
  String title = 'Delete Record?',
  String message =
      'Are you sure you want to delete this record? This action cannot be undone.',
  String confirmLabel = 'Delete',
}) async {
  bool isSubmitting = false;

  final result = await showDialog<ApiResponse<dynamic>?>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            content: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF494552),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(null),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF494552),
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);
                        final res = await onConfirmDelete();
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop(res);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFBA1A1A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        confirmLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ],
          );
        },
      );
    },
  );

  if (result == null) return false;

  if (!context.mounted) return result.isSuccess;

  if (result.isSuccess) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Record deleted successfully.'),
        backgroundColor: Color(0xFF006E70),
      ),
    );
    return true;
  }

  final err = (result.errorMessage ?? '').trim();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        err.isNotEmpty ? err : 'Unable to delete this record. Please try again.',
      ),
      backgroundColor: const Color(0xFFBA1A1A),
    ),
  );
  return false;
}
