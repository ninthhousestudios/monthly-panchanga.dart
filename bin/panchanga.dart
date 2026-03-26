import 'package:args/args.dart';
import 'package:chalkdart/chalk.dart';
import 'package:swisseph/swisseph.dart';
import 'package:panchanga/panchanga.dart';

void main(List<String> arguments) {
  final parser = ArgParser()
    ..addOption('input',
        abbr: 'i',
        help: 'Chart file for location (.chtk/.jhd/.aaf/.as/.qck/.toml/.json/.csv)')
    ..addOption('location',
        abbr: 'l',
        help: 'lat,lon,name,utcoffset (default: Yamakoti)')
    ..addOption('ayanamsa',
        abbr: 'a', defaultsTo: '98', help: 'SWE ayanamsa code (default: 98)')
    ..addFlag('utc', abbr: 'u', help: 'Display times in UTC')
    ..addFlag('savana', abbr: 's', help: 'Compute panchanga at sunrise')
    ..addFlag('calendar',
        abbr: 'c', help: 'With -s, clip events to calendar day')
    ..addFlag('long-names', abbr: 'L', help: 'Full IAST names')
    ..addFlag('timezone', abbr: 'z', help: 'Show timezone in cells')
    ..addOption('format',
        abbr: 'f',
        defaultsTo: 'color',
        allowed: ['color', 'text', 'json', 'csv'],
        help: 'Output format')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Show usage');

  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    print('Error: ${e.message}');
    print('Usage: panchanga [options] MM/YYYY [MM/YYYY ...]');
    print(parser.usage);
    return;
  }

  if (args['help'] as bool || args.rest.isEmpty) {
    print('Usage: panchanga [options] MM/YYYY [MM/YYYY ...]');
    print(parser.usage);
    return;
  }

  // Location defaults to Yamakoti.
  double geolat = yamakotiLat;
  double geolon = yamakotiLon;
  double utcOffset = yamakotiUtcOffset;
  String placeName = 'Yamakoti';

  if (args['input'] != null) {
    final chart = ChartIO.read(args['input'] as String);
    geolat = chart.birthLocation.latitude;
    geolon = chart.birthLocation.longitude;
    utcOffset = chart.utcOffsetHours;
    placeName =
        chart.birthLocation.city.isNotEmpty ? chart.birthLocation.city : 'chart location';
  } else if (args['location'] != null) {
    final parts = (args['location'] as String).split(',');
    if (parts.length < 4) {
      print('Error: --location requires lat,lon,name,utcoffset');
      return;
    }
    geolat = double.parse(parts[0]);
    geolon = double.parse(parts[1]);
    placeName = parts[2];
    utcOffset = double.parse(parts[3]);
  }

  final ayanamsa = int.parse(args['ayanamsa'] as String);
  final useUtc = args['utc'] as bool;
  final longNames = args['long-names'] as bool;
  final showTz = args['timezone'] as bool;

  PanchangaMode mode;
  if (args['savana'] as bool) {
    mode = (args['calendar'] as bool)
        ? PanchangaMode.calendar
        : PanchangaMode.savana;
  } else {
    mode = PanchangaMode.midnight;
  }

  final formatStr = args['format'] as String;
  final outputFormat = OutputFormat.values.firstWhere((f) => f.name == formatStr);

  final displayOffset = useUtc ? 0.0 : utcOffset;

  final swe = SwissEph.find();

  for (final monthArg in args.rest) {
    final parts = monthArg.replaceAll(',', '').split('/');
    if (parts.length != 2) {
      print('Error: expected MM/YYYY, got "$monthArg"');
      continue;
    }
    final month = int.parse(parts[0]);
    final year = int.parse(parts[1]);

    final days = monthlyPanchanga(
      swe,
      year: year,
      month: month,
      geolon: geolon,
      geolat: geolat,
      utcOffset: useUtc ? 0.0 : utcOffset,
      ayanamsa: ayanamsa,
      mode: mode,
    );

    // Print header.
    final useColor = outputFormat == OutputFormat.color;
    final timeRef = (mode == PanchangaMode.savana || mode == PanchangaMode.calendar)
        ? 'sunrise'
        : 'midnight';
    String tzLabel;
    if (useUtc) {
      tzLabel = 'UTC';
    } else {
      final sign = utcOffset >= 0 ? '+' : '';
      final offsetStr = utcOffset == utcOffset.truncateToDouble()
          ? '${utcOffset.toInt()}'
          : '$utcOffset';
      tzLabel = 'UTC$sign$offsetStr';
    }

    if (useColor) {
      print('');
      print(chalk.hex('#FF9933').bold('  ◉ Panchanga for $month/$year'));
      print(chalk.hex('#AAAAAA')('  $placeName  ·  ayanamsa $ayanamsa  ·  $timeRef  ·  $tzLabel'));
      print('');
    } else {
      print('Panchanga for $month/$year');
      print(placeName);
      print('Ayanamsa: $ayanamsa');
      print('All times relative to $timeRef');
      print('All times $tzLabel');
      print('');
    }

    final output = formatPanchanga(
      days,
      utcOffset: displayOffset,
      format: outputFormat,
      longNames: longNames,
      showTimezone: showTz,
    );
    print(output);
  }

  swe.close();
}
