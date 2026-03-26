import 'dart:convert';

import 'package:chalkdart/chalk.dart';

import 'monthly.dart';
import 'names.dart';
import 'tithi.dart';

/// Output format for the panchanga table.
enum OutputFormat { text, color, json, csv }

/// Convert a Julian Day to a time string (HH:MM) in the given UTC offset.
/// Returns null if [jd] is null.
String? _jdToTimeOrNull(double? jd, double utcOffset) {
  if (jd == null) return null;
  final localJd = jd + utcOffset / 24.0;
  final frac = (localJd + 0.5) % 1.0;
  final totalMinutes = (frac * 1440).round();
  final h = (totalMinutes ~/ 60) % 24;
  final m = totalMinutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

String _jdToTime(double? jd, double utcOffset, {bool showTimezone = false}) {
  final time = _jdToTimeOrNull(jd, utcOffset);
  if (time == null) return '—';
  if (showTimezone) {
    final sign = utcOffset >= 0 ? '+' : '';
    final offsetStr = utcOffset == utcOffset.truncateToDouble()
        ? '${utcOffset.toInt()}'
        : '$utcOffset';
    return '$time $sign$offsetStr';
  }
  return time;
}

// ── Unicode box-drawing ─────────────────────────────────────────────────

const _tl = '┌', _tr = '┐', _bl = '└', _br = '┘';
const _h = '─', _v = '│';
const _lj = '├', _rj = '┤', _tj = '┬', _bj = '┴', _cr = '┼';

String _hLine(List<int> widths, String left, String mid, String right) =>
    '$left${widths.map((w) => _h * (w + 2)).join(mid)}$right';

// ── Color palette ───────────────────────────────────────────────────────

// Each panchanga limb gets a distinct hue.
_Styler _cDay = chalk.white.bold.call;
_Styler _cSunrise = chalk.hex('#FF9933').call; // saffron
_Styler _cSunset = chalk.hex('#CC5500').call; // burnt orange
_Styler _cMoonrise = chalk.hex('#88BBFF').call; // pale blue
_Styler _cMoonset = chalk.hex('#5577AA').call; // steel blue
_Styler _cVara = chalk.hex('#FFCC00').call; // gold
_Styler _cNak = chalk.hex('#66FF88').call; // green
_Styler _cTithi = chalk.hex('#FF77AA').call; // rose
_Styler _cKarana = chalk.hex('#BB88FF').call; // lavender
_Styler _cYoga = chalk.hex('#00DDCC').call; // teal
_Styler _cTime = chalk.hex('#888888').call; // dim time in "next" columns
_Styler _cNa = chalk.hex('#555555').call; // dim dash
_Styler _cGrid = chalk.hex('#444444').call; // grid lines
_Styler _cHeader = chalk.hex('#AAAAAA').bold.call; // header text

typedef _Styler = String Function(String);

/// A cell that tracks both display text and visual (ANSI-free) width.
class _Cell {
  final String styled; // ANSI-colored string
  final int width; // visible character count

  _Cell(this.styled, this.width);
  _Cell.styled(String plain, _Styler style)
      : styled = style(plain),
        width = plain.length;
}

// ── Colorized table ─────────────────────────────────────────────────────

/// Format with box-drawing and chalk colors.
String formatColor(
  List<DayPanchanga> days, {
  required double utcOffset,
  bool longNames = false,
  bool showTimezone = false,
}) {
  // Column definitions: (header, styler for header, builder for cell)
  final colDefs = _buildColDefs(longNames, utcOffset, showTimezone);

  // Build all cells.
  final headerCells = colDefs.map((c) => c.header).toList();
  final dataCells = <List<_Cell>>[];
  for (final d in days) {
    dataCells.add(colDefs.map((c) => c.cell(d)).toList());
  }

  // Compute column widths from visible text.
  final colCount = colDefs.length;
  final widths = List<int>.filled(colCount, 0);
  for (var i = 0; i < colCount; i++) {
    widths[i] = headerCells[i].width;
    for (final row in dataCells) {
      if (row[i].width > widths[i]) widths[i] = row[i].width;
    }
  }

  // Render.
  final buf = StringBuffer();
  final topLine = _hLine(widths, _tl, _tj, _tr);
  final midLine = _hLine(widths, _lj, _cr, _rj);
  final botLine = _hLine(widths, _bl, _bj, _br);

  buf.writeln(_cGrid(topLine));

  // Header row.
  final hdrParts = <String>[];
  for (var i = 0; i < colCount; i++) {
    final pad = widths[i] - headerCells[i].width;
    hdrParts.add(' ${headerCells[i].styled}${' ' * pad} ');
  }
  buf.writeln('${_cGrid(_v)}${hdrParts.join(_cGrid(_v))}${_cGrid(_v)}');
  buf.writeln(_cGrid(midLine));

  // Data rows.
  for (var r = 0; r < dataCells.length; r++) {
    final row = dataCells[r];
    final parts = <String>[];
    for (var i = 0; i < colCount; i++) {
      final pad = widths[i] - row[i].width;
      parts.add(' ${row[i].styled}${' ' * pad} ');
    }
    buf.writeln('${_cGrid(_v)}${parts.join(_cGrid(_v))}${_cGrid(_v)}');

    if (r < dataCells.length - 1) {
      buf.writeln(_cGrid(midLine));
    }
  }

  buf.writeln(_cGrid(botLine));
  return buf.toString();
}

/// Column definition: header cell + cell builder.
class _ColDef {
  final _Cell header;
  final _Cell Function(DayPanchanga) cell;
  _ColDef(this.header, this.cell);
}

List<_ColDef> _buildColDefs(bool longNames, double utcOffset, bool showTimezone) {
  String t(double? jd) => _jdToTime(jd, utcOffset, showTimezone: showTimezone);
  String? tOrNull(double? jd) => _jdToTimeOrNull(jd, utcOffset);

  _Cell nextCell(double? nextJd, String nextName, _Styler nameStyle) {
    if (nextJd == null) return _Cell(_cNa('—'), 1);
    final timeStr = tOrNull(nextJd) ?? '—';
    final plain = '$timeStr $nextName';
    final styled = '${_cTime(timeStr)} ${nameStyle(nextName)}';
    return _Cell(styled, plain.length);
  }

  return [
    // Day
    _ColDef(
      _Cell.styled(longNames ? 'Day' : 'Day', _cHeader),
      (d) => _Cell.styled(d.day.toString().padLeft(2), _cDay),
    ),
    // Sunrise
    _ColDef(
      _Cell.styled(longNames ? 'Sunrise' : 'Rise', _cHeader),
      (d) => _Cell.styled(t(d.sunriseJd), _cSunrise),
    ),
    // Sunset
    _ColDef(
      _Cell.styled(longNames ? 'Sunset' : 'Set', _cHeader),
      (d) => _Cell.styled(t(d.sunsetJd), _cSunset),
    ),
    // Moonrise
    _ColDef(
      _Cell.styled(longNames ? 'Moonrise' : 'MRise', _cHeader),
      (d) => d.moonriseJd != null
          ? _Cell.styled(t(d.moonriseJd), _cMoonrise)
          : _Cell(_cNa('—'), 1),
    ),
    // Moonset
    _ColDef(
      _Cell.styled(longNames ? 'Moonset' : 'MSet', _cHeader),
      (d) => d.moonsetJd != null
          ? _Cell.styled(t(d.moonsetJd), _cMoonset)
          : _Cell(_cNa('—'), 1),
    ),
    // Vara
    _ColDef(
      _Cell.styled(longNames ? 'Vara' : 'V', _cHeader),
      (d) {
        final name = longNames ? d.vara.name : d.vara.abbreviation;
        return _Cell.styled(name, _cVara);
      },
    ),
    // Next Vara
    _ColDef(
      _Cell.styled(longNames ? 'Next Vara' : 'N.V.', _cHeader),
      (d) {
        final name = longNames ? d.nextVara.name : d.nextVara.abbreviation;
        return nextCell(d.nextVaraJd, name, _cVara);
      },
    ),
    // Nakshatra
    _ColDef(
      _Cell.styled(longNames ? 'Nakshatra' : 'N', _cHeader),
      (d) {
        final name = longNames
            ? d.nakshatra.name
            : nakshatrasAbbreviated[d.nakshatra.index];
        return _Cell.styled(name, _cNak);
      },
    ),
    // Next Nakshatra
    _ColDef(
      _Cell.styled(longNames ? 'Next Nakshatra' : 'N.N.', _cHeader),
      (d) {
        final name = longNames
            ? d.nextNakshatra.name
            : nakshatrasAbbreviated[d.nextNakshatra.index];
        return nextCell(d.nextNakshatraJd, name, _cNak);
      },
    ),
    // Tithi
    _ColDef(
      _Cell.styled(longNames ? 'Tithi' : 'T', _cHeader),
      (d) {
        final name = longNames ? _tithiLong(d.tithi) : _tithiShort(d.tithi);
        return _Cell.styled(name, _cTithi);
      },
    ),
    // Next Tithi
    _ColDef(
      _Cell.styled(longNames ? 'Next Tithi' : 'N.T.', _cHeader),
      (d) {
        final name =
            longNames ? _tithiLong(d.nextTithi) : _tithiShort(d.nextTithi);
        return nextCell(d.nextTithiJd, name, _cTithi);
      },
    ),
    // Karana
    _ColDef(
      _Cell.styled(longNames ? 'Karana' : 'K', _cHeader),
      (d) {
        final name = longNames ? d.karana.name : _abbrev(d.karana.name, 4);
        return _Cell.styled(name, _cKarana);
      },
    ),
    // Next Karana
    _ColDef(
      _Cell.styled(longNames ? 'Next Karana' : 'N.K.', _cHeader),
      (d) {
        final name =
            longNames ? d.nextKarana.name : _abbrev(d.nextKarana.name, 4);
        return nextCell(d.nextKaranaJd, name, _cKarana);
      },
    ),
    // Yoga
    _ColDef(
      _Cell.styled(longNames ? 'Yoga' : 'Y', _cHeader),
      (d) {
        final name = longNames ? d.yoga.name : _abbrevYoga(d.yoga.name);
        return _Cell.styled(name, _cYoga);
      },
    ),
    // Next Yoga
    _ColDef(
      _Cell.styled(longNames ? 'Next Yoga' : 'N.Y.', _cHeader),
      (d) {
        final name =
            longNames ? d.nextYoga.name : _abbrevYoga(d.nextYoga.name);
        return nextCell(d.nextYogaJd, name, _cYoga);
      },
    ),
  ];
}

// ── Plain text table (no ANSI) ──────────────────────────────────────────

/// Format a month of panchanga data as a bordered text table.
String formatText(
  List<DayPanchanga> days, {
  required double utcOffset,
  bool longNames = false,
  bool showTimezone = false,
}) {
  final headers = longNames
      ? [
          'Day', 'Sunrise', 'Sunset', 'Moonrise', 'Moonset',
          'Vara', 'Next Vara', 'Nakshatra', 'Next Nakshatra',
          'Tithi', 'Next Tithi', 'Karana', 'Next Karana',
          'Yoga', 'Next Yoga',
        ]
      : [
          'Day', 'Rise', 'Set', 'MRise', 'MSet',
          'V', 'N.V.', 'N', 'N.N.',
          'T', 'N.T.', 'K', 'N.K.',
          'Y', 'N.Y.',
        ];

  final rows = <List<String>>[];
  for (final d in days) {
    final varaName = longNames ? d.vara.name : d.vara.abbreviation;
    final nkName = longNames ? d.nakshatra.name : nakshatrasAbbreviated[d.nakshatra.index];
    final yogaName = longNames ? d.yoga.name : _abbrevYoga(d.yoga.name);
    final tithiName = longNames ? _tithiLong(d.tithi) : _tithiShort(d.tithi);
    final karanaName = longNames ? d.karana.name : _abbrev(d.karana.name, 4);

    final nextVaraName = longNames ? d.nextVara.name : d.nextVara.abbreviation;
    final nextNkName = longNames
        ? d.nextNakshatra.name
        : nakshatrasAbbreviated[d.nextNakshatra.index];
    final nextYogaName = longNames ? d.nextYoga.name : _abbrevYoga(d.nextYoga.name);
    final nextTithiName = longNames ? _tithiLong(d.nextTithi) : _tithiShort(d.nextTithi);
    final nextKaranaName = longNames ? d.nextKarana.name : _abbrev(d.nextKarana.name, 4);

    String t(double? jd) => _jdToTime(jd, utcOffset, showTimezone: showTimezone);

    rows.add([
      d.day.toString().padLeft(2),
      t(d.sunriseJd),
      t(d.sunsetJd),
      t(d.moonriseJd),
      t(d.moonsetJd),
      varaName,
      d.nextVaraJd != null ? '${t(d.nextVaraJd)} $nextVaraName' : '—',
      nkName,
      d.nextNakshatraJd != null ? '${t(d.nextNakshatraJd)} $nextNkName' : '—',
      tithiName,
      d.nextTithiJd != null ? '${t(d.nextTithiJd)} $nextTithiName' : '—',
      karanaName,
      d.nextKaranaJd != null ? '${t(d.nextKaranaJd)} $nextKaranaName' : '—',
      yogaName,
      d.nextYogaJd != null ? '${t(d.nextYogaJd)} $nextYogaName' : '—',
    ]);
  }

  final colCount = headers.length;
  final widths = List<int>.filled(colCount, 0);
  for (var i = 0; i < colCount; i++) {
    widths[i] = headers[i].length;
    for (final row in rows) {
      if (row[i].length > widths[i]) widths[i] = row[i].length;
    }
  }

  final buf = StringBuffer();
  final divider =
      '+${widths.map((w) => '-' * (w + 2)).join('+')}+';

  buf.writeln(divider);
  buf.writeln(
      '|${[for (var i = 0; i < colCount; i++) ' ${headers[i].padRight(widths[i])} '].join('|')}|');
  buf.writeln(divider);

  for (final row in rows) {
    buf.writeln(
        '|${[for (var i = 0; i < colCount; i++) ' ${row[i].padRight(widths[i])} '].join('|')}|');
    buf.writeln(divider);
  }

  return buf.toString();
}

// ── JSON ────────────────────────────────────────────────────────────────

String formatJson(
  List<DayPanchanga> days, {
  required double utcOffset,
  bool longNames = false,
}) {
  final list = days.map((d) {
    String t(double? jd) => _jdToTime(jd, utcOffset);
    return {
      'day': d.day,
      'sunrise': t(d.sunriseJd),
      'sunset': t(d.sunsetJd),
      'moonrise': t(d.moonriseJd),
      'moonset': t(d.moonsetJd),
      'vara': longNames ? d.vara.name : d.vara.abbreviation,
      'next_vara': d.nextVaraJd != null ? t(d.nextVaraJd) : null,
      'next_vara_name':
          longNames ? d.nextVara.name : d.nextVara.abbreviation,
      'nakshatra': longNames ? d.nakshatra.name : nakshatrasAbbreviated[d.nakshatra.index],
      'next_nakshatra': d.nextNakshatraJd != null ? t(d.nextNakshatraJd) : null,
      'next_nakshatra_name': longNames
          ? d.nextNakshatra.name
          : nakshatrasAbbreviated[d.nextNakshatra.index],
      'tithi': longNames ? _tithiLong(d.tithi) : _tithiShort(d.tithi),
      'next_tithi': d.nextTithiJd != null ? t(d.nextTithiJd) : null,
      'next_tithi_name':
          longNames ? _tithiLong(d.nextTithi) : _tithiShort(d.nextTithi),
      'karana': d.karana.name,
      'next_karana': d.nextKaranaJd != null ? t(d.nextKaranaJd) : null,
      'next_karana_name': d.nextKarana.name,
      'yoga': longNames ? d.yoga.name : _abbrevYoga(d.yoga.name),
      'next_yoga': d.nextYogaJd != null ? t(d.nextYogaJd) : null,
      'next_yoga_name':
          longNames ? d.nextYoga.name : _abbrevYoga(d.nextYoga.name),
    };
  }).toList();
  return const JsonEncoder.withIndent('  ').convert(list);
}

// ── CSV ─────────────────────────────────────────────────────────────────

String formatCsv(
  List<DayPanchanga> days, {
  required double utcOffset,
  bool longNames = false,
}) {
  final buf = StringBuffer();
  buf.writeln(
      'Day,Sunrise,Sunset,Moonrise,Moonset,Vara,Next Vara,Nakshatra,Next Nakshatra,Tithi,Next Tithi,Karana,Next Karana,Yoga,Next Yoga');

  for (final d in days) {
    String t(double? jd) => _jdToTime(jd, utcOffset);
    final varaName = longNames ? d.vara.name : d.vara.abbreviation;
    final nkName = longNames ? d.nakshatra.name : nakshatrasAbbreviated[d.nakshatra.index];
    final tithiName = longNames ? _tithiLong(d.tithi) : _tithiShort(d.tithi);
    final karanaName = d.karana.name;
    final yogaName = longNames ? d.yoga.name : _abbrevYoga(d.yoga.name);

    final nextVara = d.nextVaraJd != null
        ? '${t(d.nextVaraJd)} ${longNames ? d.nextVara.name : d.nextVara.abbreviation}'
        : '';
    final nextNk = d.nextNakshatraJd != null
        ? '${t(d.nextNakshatraJd)} ${longNames ? d.nextNakshatra.name : nakshatrasAbbreviated[d.nextNakshatra.index]}'
        : '';
    final nextTithi = d.nextTithiJd != null
        ? '${t(d.nextTithiJd)} ${longNames ? _tithiLong(d.nextTithi) : _tithiShort(d.nextTithi)}'
        : '';
    final nextKarana = d.nextKaranaJd != null
        ? '${t(d.nextKaranaJd)} ${d.nextKarana.name}'
        : '';
    final nextYoga = d.nextYogaJd != null
        ? '${t(d.nextYogaJd)} ${longNames ? d.nextYoga.name : _abbrevYoga(d.nextYoga.name)}'
        : '';

    buf.writeln([
      d.day, t(d.sunriseJd), t(d.sunsetJd), t(d.moonriseJd), t(d.moonsetJd),
      _csvEscape(varaName), _csvEscape(nextVara),
      _csvEscape(nkName), _csvEscape(nextNk),
      _csvEscape(tithiName), _csvEscape(nextTithi),
      _csvEscape(karanaName), _csvEscape(nextKarana),
      _csvEscape(yogaName), _csvEscape(nextYoga),
    ].join(','));
  }

  return buf.toString();
}

// ── Dispatcher ──────────────────────────────────────────────────────────

/// Dispatch to the right formatter.
String formatPanchanga(
  List<DayPanchanga> days, {
  required double utcOffset,
  OutputFormat format = OutputFormat.color,
  bool longNames = false,
  bool showTimezone = false,
}) {
  switch (format) {
    case OutputFormat.color:
      return formatColor(days,
          utcOffset: utcOffset, longNames: longNames, showTimezone: showTimezone);
    case OutputFormat.text:
      return formatText(days,
          utcOffset: utcOffset, longNames: longNames, showTimezone: showTimezone);
    case OutputFormat.json:
      return formatJson(days, utcOffset: utcOffset, longNames: longNames);
    case OutputFormat.csv:
      return formatCsv(days, utcOffset: utcOffset, longNames: longNames);
  }
}

// ── Helpers ─────────────────────────────────────────────────────────────

String _tithiShort(Tithi t) {
  final prefix = t.number <= 15 ? 'Ś' : 'K';
  return '$prefix${t.relative}';
}

String _tithiLong(Tithi t) {
  final paksha = t.number <= 15 ? 'śukla' : 'kṛṣṇa';
  return '$paksha ${t.relative}';
}

String _abbrev(String name, int len) {
  if (name.length <= len) return name;
  return name.substring(0, len);
}

String _abbrevYoga(String name) => _abbrev(name, 4);

String _csvEscape(String s) {
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}
