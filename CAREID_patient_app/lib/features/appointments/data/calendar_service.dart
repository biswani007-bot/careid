import 'package:flutter/services.dart';
import '../domain/models/appointment_models.dart';

class CalendarService {
  static const MethodChannel _channel = MethodChannel('com.careid.patient/calendar');

  static Future<bool> addAppointmentToCalendar(PatientAppointment appointment) async {
    try {
      final apptDate = appointment.appointmentDate;
      int startHour = 9;
      int startMinute = 0;
      int endHour = 9;
      int endMinute = 30;

      if (appointment.timeSlot.isNotEmpty && appointment.timeSlot.contains(':')) {
        final parts = appointment.timeSlot.split('-');
        final startParts = parts[0].trim().split(':');
        if (startParts.length >= 2) {
          startHour = int.tryParse(startParts[0]) ?? 9;
          startMinute = int.tryParse(startParts[1]) ?? 0;
        }
        if (parts.length > 1) {
          final endParts = parts[1].trim().split(':');
          if (endParts.length >= 2) {
            endHour = int.tryParse(endParts[0]) ?? startHour;
            endMinute = int.tryParse(endParts[1]) ?? (startMinute + 30);
          }
        } else {
          endHour = startHour;
          endMinute = startMinute + (appointment.durationMinutes ?? 30);
        }
      }

      final startDateTime = DateTime(
        apptDate.year,
        apptDate.month,
        apptDate.day,
        startHour,
        startMinute,
      );
      final endDateTime = DateTime(
        apptDate.year,
        apptDate.month,
        apptDate.day,
        endHour,
        endMinute,
      );

      final title = appointment.isVeterinary
          ? 'Veterinary Appointment: ${appointment.pet?.name ?? "Pet"} with ${appointment.doctor.name}'
          : 'Medical Appointment: ${appointment.doctor.name} (${appointment.doctor.specialty})';

      final apptRef = (appointment.appointmentNumber != null && appointment.appointmentNumber!.isNotEmpty)
          ? appointment.appointmentNumber!
          : appointment.id;
      final description = StringBuffer()
        ..writeln('CareID Appointment Reference: $apptRef')
        ..writeln('Doctor / Specialist: ${appointment.doctor.name} - ${appointment.doctor.specialty}')
        ..writeln('Clinic / Facility: ${appointment.doctor.clinic}');

      if (appointment.isVeterinary && appointment.pet != null) {
        final breed = appointment.pet!.breed;
        final petDesc = (breed != null && breed.isNotEmpty)
            ? '${appointment.pet!.name} (${appointment.pet!.species} • $breed)'
            : '${appointment.pet!.name} (${appointment.pet!.species})';
        description.writeln('Patient (Pet): $petDesc');
      }
      if (appointment.reasonForVisit.isNotEmpty) {
        description.writeln('Consultation Reason: ${appointment.reasonForVisit}');
      }

      final location = appointment.facility?.formattedAddress?.isNotEmpty == true
          ? appointment.facility!.formattedAddress!
          : (appointment.facility?.streetAddress?.isNotEmpty == true
              ? appointment.facility!.streetAddress!
              : appointment.doctor.clinic);

      final result = await _channel.invokeMethod<bool>('insertCalendarEvent', {
        'title': title,
        'description': description.toString(),
        'location': location,
        'startMillis': startDateTime.millisecondsSinceEpoch,
        'endMillis': endDateTime.millisecondsSinceEpoch,
      });

      return result ?? false;
    } on PlatformException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }
}
