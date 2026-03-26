import 'package:swisseph/swisseph.dart';

import 'nakshatra.dart' show nakshatraSpan;

/// Dhruva GC Equatorial ayanamsa (libaditya ayanamsa 98).
///
/// Anchors the nakshatra system equatorially on Sgr A* (the Galactic Center),
/// placing it at the midpoint of Mula. Ashvini begins 18 nakshatras before
/// the Mula midpoint. All coordinates are equatorial (right ascension).
///
/// Returns the number of degrees from the beginning of Ashvini, measured
/// along the equator, for the body [planet] at Julian day [jdUt].
double dhruvaGcEquatorial(SwissEph swe, double jdUt, int planet) {
  // Equatorial longitude (RA) of Sgr A*
  final gc = swe.fixstar2Ut(',SgrA*', jdUt, seFlgEquatorial);
  final gcEqu = gc.longitude;

  // Mula midpoint = GC - half a nakshatra
  final mula = gcEqu - (nakshatraSpan / 2);
  // Ashvini start = 18 nakshatras before Mula midpoint
  final ashvini = mula - (18 * nakshatraSpan);

  // Equatorial longitude of the planet
  final result = swe.calcUt(jdUt, planet, seFlgEquatorial);
  var equLong = result.longitude;

  if (equLong < ashvini) {
    equLong += 360;
  }
  return equLong - ashvini;
}

/// Vedanga Jyotisha Ecliptic ayanamsa (libaditya ayanamsa 99).
///
/// Places the beginning of Dhanishta at the winter solstice (270° ecliptic),
/// which puts Ashvini at 360° - (270° + 5 × nakshatra_span) from the
/// vernal equinox. This is a fixed offset of 23°20' added to the tropical
/// ecliptic longitude.
///
/// [tropicalLongitude] is the tropical ecliptic longitude of the body.
double vedangaJyotishaEcliptic(double tropicalLongitude) {
  // Ashvini is 5 nakshatras after Dhanishta (nakshatras 22→27, then Ashvini)
  // Dhanishta starts at 270° ecliptic (winter solstice)
  final ashviniOffset = 360 - (270 + 5 * nakshatraSpan);
  return (tropicalLongitude + ashviniOffset) % 360;
}
