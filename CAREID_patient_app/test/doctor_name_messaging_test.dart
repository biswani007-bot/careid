import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/chat/data/patient_messaging_service.dart';

void main() {
  group('Doctor display name formatting in Messages', () {
    test('1. Doctor with first and last name', () {
      expect(
        formatDoctorDisplayName(null, firstName: 'Sarah', lastName: 'Jenkins'),
        'Dr. Sarah Jenkins',
      );
      expect(
        doctorAvatarInitial('Dr. Sarah Jenkins'),
        'S',
      );
    });

    test('2. Doctor with a long name', () {
      const longName = 'Dr. Alexander Bartholomew Montgomery-Worthington, MD';
      expect(formatDoctorDisplayName(longName), longName);
      expect(doctorAvatarInitial(longName), 'A');
    });

    test('3. Doctor with missing profile fields falls back to Doctor instead of Dr.', () {
      expect(formatDoctorDisplayName('Dr.'), 'Doctor');
      expect(formatDoctorDisplayName('Dr. '), 'Doctor');
      expect(formatDoctorDisplayName(''), 'Doctor');
      expect(formatDoctorDisplayName(null), 'Doctor');
      expect(doctorAvatarInitial('Dr.'), 'D');
      expect(doctorAvatarInitial('Doctor'), 'D');
      expect(isMissingDoctorName('Dr.'), isTrue);
      expect(isMissingDoctorName('Doctor'), isTrue);
    });

    test('4. Doctor with existing Dr. prefix does not duplicate prefix', () {
      expect(formatDoctorDisplayName('Dr. Sarah Jenkins, MD'), 'Dr. Sarah Jenkins, MD');
      expect(formatDoctorDisplayName('Dr. Dr. Meera Rao'), 'Dr. Meera Rao');
      expect(formatDoctorDisplayName('dr. arjun sen'), 'Dr. arjun sen');
    });

    test('5. Multiple conversations with different doctors keep correct association', () {
      final conv1 = PatientChatConversation.fromJson({
        'id': 'conv-1',
        'patientProfileId': 'pat-1',
        'doctorId': 'doc-1',
        'doctorName': 'Dr. Sarah Jenkins, MD',
        'lastMessageAt': '2026-12-11T10:00:00.000Z',
        'unreadCount': 2,
      });
      final conv2 = PatientChatConversation.fromJson({
        'id': 'conv-2',
        'patientProfileId': 'pat-1',
        'doctorId': 'doc-2',
        'doctorName': 'Dr.',
        'doctorProfile': {
          'id': 'doc-2',
          'fullName': 'Dr. Arjun Sen, MD',
        },
        'lastMessageAt': '2026-12-11T09:00:00.000Z',
        'unreadCount': 0,
      });
      final conv3 = PatientChatConversation.fromJson({
        'id': 'conv-3',
        'patientProfileId': 'pat-1',
        'doctorId': 'doc-3',
        'doctorName': 'Dr.',
        'lastMessageAt': '2026-12-11T08:00:00.000Z',
        'unreadCount': 1,
      });

      expect(conv1.doctorName, 'Dr. Sarah Jenkins, MD');
      expect(conv2.doctorName, 'Dr. Arjun Sen, MD');
      expect(conv3.doctorName, 'Doctor');
      expect(conv1.unreadCount, 2);
    });
  });
}
