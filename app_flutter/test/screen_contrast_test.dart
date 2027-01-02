// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ui/screens/palette.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const texts = {'cream': GebetaColors.cream, 'gold': GebetaColors.gold};

  for (final wood in GebetaColors.background) {
    test('text is readable on $wood, bare and on a panel', () {
      final panel = Color.alphaBlend(GebetaColors.panel, wood);
      for (final text in texts.entries) {
        for (final back in [wood, panel]) {
          expect(contrast(text.value, back), greaterThanOrEqualTo(4.5),
              reason: '${text.key} on $back');
        }
      }
    });
  }
}
