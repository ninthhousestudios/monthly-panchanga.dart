import 'package:swisseph/swisseph.dart';

/// Result of a rise/set calculation.
/// [jd] is the Julian Day UT of the event, or `null` if the body
/// is circumpolar (never rises/sets) at the given location.
class RiseSetTime {
  final double? jd;
  const RiseSetTime(this.jd);

  bool get occurred => jd != null;

  @override
  String toString() => jd != null ? 'RiseSetTime($jd)' : 'RiseSetTime(N/A)';
}

/// Compute sunrise for a given JD at the given geographic coordinates.
double? sunrise(SwissEph swe, double jdUt,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  return _riseSet(swe, jdUt, seSun, seCalcRise,
      geolon: geolon, geolat: geolat, geoalt: geoalt);
}

/// Compute sunset for a given JD at the given geographic coordinates.
double? sunset(SwissEph swe, double jdUt,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  return _riseSet(swe, jdUt, seSun, seCalcSet,
      geolon: geolon, geolat: geolat, geoalt: geoalt);
}

/// Compute moonrise for a given JD at the given geographic coordinates.
double? moonrise(SwissEph swe, double jdUt,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  return _riseSet(swe, jdUt, seMoon, seCalcRise,
      geolon: geolon, geolat: geolat, geoalt: geoalt);
}

/// Compute moonset for a given JD at the given geographic coordinates.
double? moonset(SwissEph swe, double jdUt,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  return _riseSet(swe, jdUt, seMoon, seCalcSet,
      geolon: geolon, geolat: geolat, geoalt: geoalt);
}

double? _riseSet(SwissEph swe, double jdUt, int body, int rsmi,
    {required double geolon, required double geolat, double geoalt = 0.0}) {
  final result = swe.riseTrans(jdUt, body,
      rsmi: rsmi, geolon: geolon, geolat: geolat, geoalt: geoalt);
  // returnFlag -2 means circumpolar — body never rises or sets
  if (result.returnFlag == -2) return null;
  return result.transitTime;
}
