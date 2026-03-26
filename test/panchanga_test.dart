import 'package:panchanga/panchanga.dart';
import 'package:test/test.dart';

// Linear motion model for next_* tests.
// Sun: 1°/day.  Moon: 13.2°/day.  Both constant speed.
// Relative (moon−sun): 12.2°/day.  Combined (sun+moon): 14.2°/day.
// With a linear model Newton is exact in one step, so bisection
// refines to floating-point precision.

({
  double sun,
  double moon,
  double sunSpeed,
  double moonSpeed,
}) _linearEcliptic(double jd) => (
      sun: (jd * 1.0) % 360,
      moon: (jd * 13.2) % 360,
      sunSpeed: 1.0,
      moonSpeed: 13.2,
    );

// Sidereal — same values (pretend zero ayanamsa).
({
  double sun,
  double moon,
  double sunSpeed,
  double moonSpeed,
}) _linearSidereal(double jd) => _linearEcliptic(jd);

({double longitude, double speed}) _linearMoonSidereal(double jd) => (
      longitude: (jd * 13.2) % 360,
      speed: 13.2,
    );

void main() {
  group('Tithi', () {
    test('new moon (conjunction) is tithi 30', () {
      // Sun and moon at the same longitude → end of cycle → tithi 30
      // (just before exact conjunction, very little remaining)
      final t = calcTithi(100.0, 99.5);
      // 99.5 - 100.0 = -0.5, mod 360 = 359.5, / 12 = 29.958...
      expect(t.number, 30);
      expect(t.type, 'pūrṇa'); // 30 mod 5 = 0, (30-1)%5 = 4 → pūrṇa
    });

    test('full moon (opposition) is tithi 15', () {
      final t = calcTithi(0.0, 180.0);
      expect(t.number, 16); // 180/12 = 15.0, int = 15, +1 = 16
      // Actually at exact 180° the fraction is 0, so it's the start of tithi 16.
      // Tithi 15 is the last one before opposition completes.
      // Let's verify with 179°:
      final t2 = calcTithi(0.0, 179.0);
      expect(t2.number, 15);
    });

    test('tithi type cycles', () {
      // Tithi 1 → nanda, 2 → bhadra, ..., 6 → nanda again
      expect(calcTithi(0.0, 1.0).type, 'nanda'); // tithi 1
      expect(calcTithi(0.0, 13.0).type, 'bhadra'); // tithi 2
      expect(calcTithi(0.0, 25.0).type, 'jāya'); // tithi 3
      expect(calcTithi(0.0, 37.0).type, 'ṛkta'); // tithi 4
      expect(calcTithi(0.0, 49.0).type, 'pūrṇa'); // tithi 5
      expect(calcTithi(0.0, 61.0).type, 'nanda'); // tithi 6
    });

    test('elapsed + remaining = 12', () {
      final t = calcTithi(45.0, 123.4);
      expect(t.degreesElapsed + t.degreesRemaining, closeTo(12.0, 1e-10));
    });
  });

  group('Karana', () {
    test('first karana of tithi 1', () {
      final t = calcTithi(0.0, 1.0);
      final k = calcKarana(0.0, 1.0, t);
      expect(t.number, 1);
      // First half of tithi 1 → kiṃtughna
      expect(k.name, 'kiṃtughna');
      expect(k.half, 0);
    });

    test('second karana of tithi 1', () {
      final t = calcTithi(0.0, 10.0);
      final k = calcKarana(0.0, 10.0, t);
      expect(t.number, 1);
      // 10° into tithi 1, remaining = 2°, so second half
      expect(k.name, 'bava');
      expect(k.half, 1);
    });

    test('elapsed + remaining = 6', () {
      final t = calcTithi(10.0, 77.7);
      final k = calcKarana(10.0, 77.7, t);
      expect(k.degreesElapsed + k.degreesRemaining, closeTo(6.0, 1e-10));
    });
  });

  group('Nakshatra', () {
    test('0° sidereal is aśvinī', () {
      final n = calcNakshatra(0.5);
      expect(n.name, 'aśvinī');
      expect(n.number, 1);
    });

    test('nakshatra at 30° sidereal', () {
      // 30 / 13.333... = 2.25, index 2 → kṛttikā
      final n = calcNakshatra(30.0);
      expect(n.name, 'kṛttikā');
      expect(n.number, 3);
    });

    test('pada calculation', () {
      // Each pada is 13°20'/4 = 3°20' = 3.333...°
      // At 1° into aśvinī → pada 1
      expect(calcNakshatra(1.0).pada, 1);
      // At 4° into aśvinī → pada 2
      expect(calcNakshatra(4.0).pada, 2);
      // At 7° into aśvinī → pada 3
      expect(calcNakshatra(7.0).pada, 3);
      // At 11° into aśvinī → pada 4
      expect(calcNakshatra(11.0).pada, 4);
    });

    test('elapsed + remaining = nakshatraSpan', () {
      final n = calcNakshatra(222.2);
      expect(
        n.degreesElapsed + n.degreesRemaining,
        closeTo(nakshatraSpan, 1e-10),
      );
    });

    test('wraps around at 360', () {
      final n = calcNakshatra(361.0);
      expect(n.name, calcNakshatra(1.0).name);
    });
  });

  // --- next_* boundary search tests ---
  // With constant-speed linear model, Newton is exact in one step.
  // Bisection then refines to ~1e-8 day tolerance (~0.86 ms).
  //
  //   Tithi:     12° / 12.2°/day = 0.983606557... days
  //   Karana:     6° / 12.2°/day = 0.491803278... days
  //   Nakshatra: 13⅓° / 13.2°/day = 1.010101010... days
  //   Yoga:      13⅓° / 14.2°/day = 0.938967136... days

  group('nextTithi', () {
    test('finds the next tithi boundary', () {
      final result = nextTithi(0.0, _linearEcliptic);
      expect(result.tithi.number, 2);
      expect(result.jd, greaterThan(0.0));
    });

    test('boundary JD matches theoretical value to high precision', () {
      final expected = 12.0 / 12.2;
      final result = nextTithi(0.0, _linearEcliptic);
      expect(result.jd, closeTo(expected, 1e-6));
    });

    test('advances through successive boundaries', () {
      final first = nextTithi(0.0, _linearEcliptic);
      final second = nextTithi(first.jd, _linearEcliptic);
      expect(second.tithi.number, 3);
      expect(second.jd, closeTo(24.0 / 12.2, 1e-6));
    });
  });

  group('nextKarana', () {
    test('finds the next karana boundary', () {
      final result = nextKarana(0.0, _linearEcliptic);
      expect(result.karana.name, 'bava');
      expect(result.jd, greaterThan(0.0));
    });

    test('boundary JD matches theoretical value to high precision', () {
      final expected = 6.0 / 12.2;
      final result = nextKarana(0.0, _linearEcliptic);
      expect(result.jd, closeTo(expected, 1e-6));
    });
  });

  group('nextNakshatra', () {
    test('finds the next nakshatra boundary', () {
      final result = nextNakshatra(0.0, _linearMoonSidereal);
      expect(result.nakshatra.index, 1);
      expect(result.nakshatra.name, 'bharaṇī');
      expect(result.jd, greaterThan(0.0));
    });

    test('boundary JD matches theoretical value to high precision', () {
      final expected = nakshatraSpan / 13.2;
      final result = nextNakshatra(0.0, _linearMoonSidereal);
      expect(result.jd, closeTo(expected, 1e-6));
    });
  });

  group('nextYoga', () {
    test('finds the next yoga boundary', () {
      final result = nextYoga(0.0, _linearSidereal);
      expect(result.yoga.number, 2);
      expect(result.yoga.name, 'prīti');
      expect(result.jd, greaterThan(0.0));
    });

    test('boundary JD matches theoretical value to high precision', () {
      final expected = yogaSpan / 14.2;
      final result = nextYoga(0.0, _linearSidereal);
      expect(result.jd, closeTo(expected, 1e-6));
    });

    test('advances through successive boundaries', () {
      final first = nextYoga(0.0, _linearSidereal);
      final second = nextYoga(first.jd, _linearSidereal);
      expect(second.yoga.number, 3);
      expect(second.jd, closeTo(2 * yogaSpan / 14.2, 1e-6));
    });
  });

  group('Vara', () {
    test('known date: 2024-01-01 00:00 UT is Monday', () {
      // JD 2460310.5 = 2024-01-01 00:00 UT. At Yamakoti (UTC+12) it's
      // noon Mon Jan 1. Last Yamakoti sunrise was 18:00 UT Dec 31 → Monday.
      final v = calcVara(2460310.5);
      expect(v.name, 'somavāra'); // Monday
      expect(v.index, 1);
    });

    test('vara changes at 18:00 UT (Yamakoti sunrise)', () {
      // Just before 18:00 UT on Jan 1 → still Monday
      final before = calcVara(2460310.5 + 17.99 / 24.0);
      expect(before.index, 1); // Monday

      // Just after 18:00 UT on Jan 1 → Tuesday
      final after = calcVara(2460310.5 + 18.01 / 24.0);
      expect(after.index, 2); // Tuesday
    });

    test('vara index cycles 0-6', () {
      // JD 2460310.5 = Monday (1). Go back 1 day for Sunday (0).
      // Sunday at 00:00 UT = JD 2460309.5
      for (var i = 0; i < 7; i++) {
        final day = calcVara(2460309.5 + i);
        expect(day.index, i, reason: 'day offset $i should be index $i');
      }
    });

    test('abbreviation matches index', () {
      final v = calcVara(2460310.5);
      expect(v.abbreviation, 'som');
    });
  });

  group('nextVara', () {
    test('finds next vara change with mock sunrise', () {
      // Mock: next Yamakoti sunrise is at jd + 0.5 days
      double mockSunrise(double jd) => jd + 0.5;
      final result = nextVara(2460310.5, mockSunrise);
      expect(result.jd, 2460311.0);
      expect(result.vara.index, isNonNegative);
    });

    test('returns correct vara at the sunrise point', () {
      // Mock sunrise returns 18:01 UT Jan 1 → Tuesday
      double mockSunrise(double jd) => 2460310.5 + 18.01 / 24.0;
      final result = nextVara(2460310.5, mockSunrise);
      expect(result.vara.name, 'maṅgalavāra');
    });
  });

  group('vedangaJyotishaEcliptic', () {
    test('offset is 23°20\'', () {
      // ashviniOffset = 360 - (270 + 5 * 13.333...) = 360 - 336.666... = 23.333...
      final sid = vedangaJyotishaEcliptic(0.0);
      expect(sid, closeTo(23.0 + 20.0 / 60.0, 1e-10));
    });

    test('1° past winter solstice is in Dhaniṣṭhā', () {
      // 271° tropical → well inside Dhanishta
      final sid = vedangaJyotishaEcliptic(271.0);
      final nak = calcNakshatra(sid);
      expect(nak.name, 'dhaniṣṭhā');
    });

    test('wraps around at 360', () {
      final a = vedangaJyotishaEcliptic(350.0);
      final b = vedangaJyotishaEcliptic(350.0 + 360.0);
      expect(a, closeTo(b, 1e-10));
    });
  });

  group('Yoga', () {
    test('yoga at sum = 0 is viṣkambha', () {
      final y = calcYoga(0.0, 0.5);
      expect(y.name, 'viṣkambha');
      expect(y.number, 1);
    });

    test('yoga at sum ≈ 13°20\' is prīti', () {
      final y = calcYoga(7.0, 7.0);
      // sum = 14°, 14 / 13.333 = 1.05 → index 1 → prīti
      expect(y.name, 'prīti');
      expect(y.number, 2);
    });

    test('elapsed + remaining = yogaSpan', () {
      final y = calcYoga(100.0, 200.0);
      expect(
        y.degreesElapsed + y.degreesRemaining,
        closeTo(yogaSpan, 1e-10),
      );
    });

    test('wraps at 360', () {
      final y1 = calcYoga(180.0, 185.0);
      final y2 = calcYoga(0.0, 5.0);
      expect(y1.name, y2.name);
    });
  });
}
