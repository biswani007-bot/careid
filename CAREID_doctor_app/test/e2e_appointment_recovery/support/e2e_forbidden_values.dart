import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// All R1 & Baseline Survey hardcoded prototype strings and stock assets
/// that must NEVER appear in recovered Doctor App UI or fallback paths.
class E2eForbiddenValues {
  static const List<String> forbiddenStrings = [
    'Dr. Sarah Jenkins',
    'Mount Sinai Hospital',
    'Mount Sinai Heart Center',
    'Heart Center',
    'Suite 400',
    '1190 5th Ave',
    'New York, NY',
    'Room 412',
    'Check-in Kiosk 2',
    'CareID Medical Center',
    'Sarah Sterling',
    'Robert J. Sterling',
    '#8472-9901',
    'BlueCross',
    'Penicillin',
    'Stage 1 Hypertension',
    'Ref #REF-4491',
    '#REF-4491',
    '#APT-88204-NY',
    'CBC & Comprehensive Lipid Panel',
    'Lumbar Spine MRI',
    'Cardiology SOAP Note',
    '5 Shared',
    'In 2 Hours',
    'IMMINENT (In 2h)',
    '45-minute',
    '45 Mins',
    'Oct 18, 2026',
    '08:42 AM EST',
    '2026-10-24',
    'Persistent lower back pain',
    'Physician called to emergency cardiac catheterization lab.',
    'Physician Emergency Duty',
    'Epic/Cerner',
    'encrypted cancellation SMS',
    'Arthur Miller',
    'Liam Carter',
    'Eleanor Thompson',
  ];

  static const List<String> forbiddenAssetPaths = [
    'assets/images/patient_sterling.png',
    'assets/images/patient_eleanor_summary.png',
    'assets/images/patient_eleanor_profile.png',
    'assets/images/doctor_vance_avatar.png',
    'assets/images/doctor_profile_avatar_appbar.png',
    'assets/images/doctor_avatar.png',
  ];

  static void expectZeroForbiddenStrings(WidgetTester tester) {
    final textWidgets = tester.widgetList<Text>(find.byType(Text));
    final editableWidgets = tester.widgetList<EditableText>(find.byType(EditableText));
    final richTexts = tester.widgetList<RichText>(find.byType(RichText));

    final collected = <String>[
      for (final t in textWidgets) t.data ?? '',
      for (final e in editableWidgets) e.controller.text,
      for (final r in richTexts) r.text.toPlainText(),
    ];
    final joined = collected.join('\n');

    for (final forbidden in forbiddenStrings) {
      expect(
        joined.contains(forbidden),
        isFalse,
        reason: 'Found R1 forbidden hardcoded string "$forbidden" in widget tree.',
      );
    }
  }

  static void expectZeroForbiddenAssets(WidgetTester tester) {
    final images = tester.widgetList<Image>(find.byType(Image));
    for (final img in images) {
      final provider = img.image;
      if (provider is AssetImage) {
        for (final forbiddenAsset in forbiddenAssetPaths) {
          expect(
            provider.assetName,
            isNot(equals(forbiddenAsset)),
            reason: 'Found forbidden stock asset "$forbiddenAsset" in Image widget.',
          );
        }
      }
    }
  }

  static void expectZeroForbiddenStringsAndAssets(WidgetTester tester) {
    expectZeroForbiddenStrings(tester);
    expectZeroForbiddenAssets(tester);
  }
}
