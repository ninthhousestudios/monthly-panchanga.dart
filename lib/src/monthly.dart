import 'package:swisseph/swisseph.dart';

import 'ayanamsa.dart';
import 'karana.dart';
import 'nakshatra.dart';
import 'next.dart';
import 'rise_set.dart' as rs;
import 'tithi.dart';
import 'vara.dart';
import 'yoga.dart';

/// How the panchanga day is computed.
enum PanchangaMode {
  /// Panchanga at midnight; events within calendar day (midnight→midnight).
  midnight,

  /// Panchanga at sunrise; events within savana day (sunrise→next sunrise).
  savana,

  /// Panchanga at sunrise; events within calendar day (midnight→midnight).
  calendar,
}

/// One day's panchanga data.
class DayPanchanga {
  final int day;
  final double jd;

  // Rise/set times (null = circumpolar / doesn't occur)
  final double? sunriseJd;
  final double? sunsetJd;
  final double? moonriseJd;
  final double? moonsetJd;

  // Current values
  final Vara vara;
  final Tithi tithi;
  final Karana karana;
  final Nakshatra nakshatra;
  final Yoga yoga;

  // Next boundary times (null = outside display window)
  final double? nextVaraJd;
  final double? nextTithiJd;
  final double? nextKaranaJd;
  final double? nextNakshatraJd;
  final double? nextYogaJd;

  // Next boundary values
  final Vara nextVara;
  final Tithi nextTithi;
  final Karana nextKarana;
  final Nakshatra nextNakshatra;
  final Yoga nextYoga;

  const DayPanchanga({
    required this.day,
    required this.jd,
    this.sunriseJd,
    this.sunsetJd,
    this.moonriseJd,
    this.moonsetJd,
    required this.vara,
    required this.tithi,
    required this.karana,
    required this.nakshatra,
    required this.yoga,
    this.nextVaraJd,
    this.nextTithiJd,
    this.nextKaranaJd,
    this.nextNakshatraJd,
    this.nextYogaJd,
    required this.nextVara,
    required this.nextTithi,
    required this.nextKarana,
    required this.nextNakshatra,
    required this.nextYoga,
  });
}

/// Compute a full month of panchanga data.
///
/// [swe] must already have its ephemeris path set if using file-based ephe.
/// [year], [month] define the calendar month.
/// [geolon], [geolat], [geoalt] define the location.
/// [utcOffset] is hours east of UTC (e.g. -5 for EST, +5.5 for IST).
/// [ayanamsa] is the Swiss Ephemeris sidereal mode code (default 98 = Dhruva GC Equatorial).
/// [mode] controls midnight vs savana vs calendar computation.
List<DayPanchanga> monthlyPanchanga(
  SwissEph swe, {
  required int year,
  required int month,
  required double geolon,
  required double geolat,
  double geoalt = 0.0,
  required double utcOffset,
  int ayanamsa = 98,
  PanchangaMode mode = PanchangaMode.midnight,
}) {
  final results = <DayPanchanga>[];

  // Determine number of days in the month.
  final daysInMonth = DateTime(year, month + 1, 0).day;

  for (int day = 1; day <= daysInMonth; day++) {
    // JD at local midnight for this day.
    final jdMidnight = swe.julday(year, month, day, -utcOffset);

    // Rise/set times
    final sunriseJd =
        rs.sunrise(swe, jdMidnight, geolon: geolon, geolat: geolat, geoalt: geoalt);
    final sunsetJd =
        rs.sunset(swe, jdMidnight, geolon: geolon, geolat: geolat, geoalt: geoalt);
    final moonriseJd =
        rs.moonrise(swe, jdMidnight, geolon: geolon, geolat: geolat, geoalt: geoalt);
    final moonsetJd =
        rs.moonset(swe, jdMidnight, geolon: geolon, geolat: geolat, geoalt: geoalt);

    // Determine the JD at which to compute panchanga values, and the
    // display window [lowerBound, upperBound) for "next" times.
    double computeJd;
    double lowerBound;
    double upperBound;

    switch (mode) {
      case PanchangaMode.midnight:
        computeJd = jdMidnight;
        lowerBound = jdMidnight;
        upperBound = jdMidnight + 1.0;
      case PanchangaMode.savana:
        computeJd = sunriseJd ?? jdMidnight;
        lowerBound = computeJd;
        // Next day's sunrise as upper bound
        final nextMidnight = swe.julday(year, month, day + 1, -utcOffset);
        final nextSunrise =
            rs.sunrise(swe, nextMidnight, geolon: geolon, geolat: geolat, geoalt: geoalt);
        upperBound = nextSunrise ?? (jdMidnight + 1.0);
      case PanchangaMode.calendar:
        computeJd = sunriseJd ?? jdMidnight;
        lowerBound = jdMidnight;
        upperBound = jdMidnight + 1.0;
    }

    // Build ephemeris callbacks for the boundary finders.
    final eclipticAt = _makeEclipticStateAt(swe);
    final siderealAt = _makeSiderealStateAt(swe, ayanamsa);
    final moonSiderealAt = _makeMoonSiderealStateAt(swe, ayanamsa);
    final sunriseAt = _makeSunriseAt(swe, geolon: geolon, geolat: geolat, geoalt: geoalt);

    // Compute current values at computeJd.
    final sunLon = _sunLon(swe, computeJd);
    final moonLon = _moonLon(swe, computeJd);
    final sunSid = _siderealLon(swe, computeJd, seSun, ayanamsa);
    final moonSid = _siderealLon(swe, computeJd, seMoon, ayanamsa);

    final currentVara = calcVara(computeJd);
    final currentTithi = calcTithi(sunLon, moonLon);
    final currentKarana = calcKarana(sunLon, moonLon, currentTithi);
    final currentNakshatra = calcNakshatra(moonSid);
    final currentYoga = calcYoga(sunSid, moonSid);

    // Compute next boundaries.
    final nv = nextVara(computeJd, sunriseAt);
    final nt = nextTithi(computeJd, eclipticAt);
    final nk = nextKarana(computeJd, eclipticAt);
    final nn = nextNakshatra(computeJd, moonSiderealAt);
    final ny = nextYoga(computeJd, siderealAt);

    // Clip times to the display window.
    double? clip(double? jd) =>
        (jd != null && jd > lowerBound && jd < upperBound) ? jd : null;

    results.add(DayPanchanga(
      day: day,
      jd: jdMidnight,
      sunriseJd: sunriseJd,
      sunsetJd: sunsetJd,
      moonriseJd: clip(moonriseJd),
      moonsetJd: clip(moonsetJd),
      vara: currentVara,
      tithi: currentTithi,
      karana: currentKarana,
      nakshatra: currentNakshatra,
      yoga: currentYoga,
      nextVaraJd: clip(nv.jd),
      nextTithiJd: clip(nt.jd),
      nextKaranaJd: clip(nk.jd),
      nextNakshatraJd: clip(nn.jd),
      nextYogaJd: clip(ny.jd),
      nextVara: nv.vara,
      nextTithi: nt.tithi,
      nextKarana: nk.karana,
      nextNakshatra: nn.nakshatra,
      nextYoga: ny.yoga,
    ));
  }

  return results;
}

// ── Ephemeris helpers ──────────────────────────────────────────────────

double _sunLon(SwissEph swe, double jdUt) {
  final r = swe.calcUt(jdUt, seSun, seFlgSpeed);
  return r.longitude;
}

double _moonLon(SwissEph swe, double jdUt) {
  final r = swe.calcUt(jdUt, seMoon, seFlgSpeed);
  return r.longitude;
}

double _siderealLon(SwissEph swe, double jdUt, int body, int ayanamsa) {
  if (ayanamsa == 98) {
    return dhruvaGcEquatorial(swe, jdUt, body);
  } else if (ayanamsa == 99) {
    final tropLon = swe.calcUt(jdUt, body, seFlgSpeed).longitude;
    return vedangaJyotishaEcliptic(tropLon);
  } else {
    swe.setSidMode(ayanamsa);
    final r = swe.calcUt(jdUt, body, seFlgSidereal | seFlgSpeed);
    return r.longitude;
  }
}

({double sun, double moon, double sunSpeed, double moonSpeed}) _siderealState(
    SwissEph swe, double jdUt, int ayanamsa) {
  if (ayanamsa == 98) {
    // Dhruva GC Equatorial doesn't give us speeds directly.
    // Approximate via finite difference (±0.005 day ≈ 7 min).
    const dt = 0.005;
    final sunA = dhruvaGcEquatorial(swe, jdUt - dt, seSun);
    final sunB = dhruvaGcEquatorial(swe, jdUt + dt, seSun);
    final moonA = dhruvaGcEquatorial(swe, jdUt - dt, seMoon);
    final moonB = dhruvaGcEquatorial(swe, jdUt + dt, seMoon);
    return (
      sun: dhruvaGcEquatorial(swe, jdUt, seSun),
      moon: dhruvaGcEquatorial(swe, jdUt, seMoon),
      sunSpeed: _wrapDiff(sunB - sunA) / (2 * dt),
      moonSpeed: _wrapDiff(moonB - moonA) / (2 * dt),
    );
  } else if (ayanamsa == 99) {
    final tropSun = swe.calcUt(jdUt, seSun, seFlgSpeed);
    final tropMoon = swe.calcUt(jdUt, seMoon, seFlgSpeed);
    return (
      sun: vedangaJyotishaEcliptic(tropSun.longitude),
      moon: vedangaJyotishaEcliptic(tropMoon.longitude),
      sunSpeed: tropSun.longitudeSpeed,
      moonSpeed: tropMoon.longitudeSpeed,
    );
  } else {
    swe.setSidMode(ayanamsa);
    final s = swe.calcUt(jdUt, seSun, seFlgSidereal | seFlgSpeed);
    final m = swe.calcUt(jdUt, seMoon, seFlgSidereal | seFlgSpeed);
    return (
      sun: s.longitude,
      moon: m.longitude,
      sunSpeed: s.longitudeSpeed,
      moonSpeed: m.longitudeSpeed,
    );
  }
}

double _wrapDiff(double d) {
  d = d % 360;
  if (d > 180) d -= 360;
  if (d < -180) d += 360;
  return d;
}

// ── Callback factories ─────────────────────────────────────────────────

EclipticStateAt _makeEclipticStateAt(SwissEph swe) {
  return (double jd) {
    final s = swe.calcUt(jd, seSun, seFlgSpeed);
    final m = swe.calcUt(jd, seMoon, seFlgSpeed);
    return (
      sun: s.longitude,
      moon: m.longitude,
      sunSpeed: s.longitudeSpeed,
      moonSpeed: m.longitudeSpeed,
    );
  };
}

SiderealStateAt _makeSiderealStateAt(SwissEph swe, int ayanamsa) {
  return (double jd) => _siderealState(swe, jd, ayanamsa);
}

MoonSiderealStateAt _makeMoonSiderealStateAt(SwissEph swe, int ayanamsa) {
  return (double jd) {
    final state = _siderealState(swe, jd, ayanamsa);
    return (longitude: state.moon, speed: state.moonSpeed);
  };
}

SunriseAt _makeSunriseAt(SwissEph swe,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  return (double jd) {
    final result = rs.sunrise(swe, jd, geolon: geolon, geolat: geolat, geoalt: geoalt);
    // If circumpolar, fall back to approximate Yamakoti sunrise
    return result ?? (jd + 0.5);
  };
}
