import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'scanner.dart';
import 'weak_ports.dart';

class Report {
  final String id;
  final String target;
  final String command;
  final DateTime date;
  final List<ScanResult> results;

  Report({
    required this.id,
    required this.target,
    required this.command,
    required this.date,
    required this.results,
  });

  int get weakCount =>
      results.where((r) => r.risk.index >= Risk.alto.index).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'target': target,
        'command': command,
        'date': date.toIso8601String(),
        'results': results.map((r) => r.toJson()).toList(),
      };

  factory Report.fromJson(Map<String, dynamic> j) => Report(
        id: j['id'],
        target: j['target'],
        command: j['command'],
        date: DateTime.parse(j['date']),
        results: (j['results'] as List)
            .map((e) => ScanResult.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  /// Texto listo para enviar por correo o WhatsApp a la empresa.
  String toText() {
    final b = StringBuffer();
    b.writeln('REPORTE DE SEGURIDAD - NMAPZ');
    b.writeln('Objetivo: $target');
    b.writeln('Fecha: ${date.toLocal().toString().substring(0, 16)}');
    b.writeln('Comando: $command');
    b.writeln('Puertos abiertos: ${results.length}');
    b.writeln('Servicios débiles (alto o crítico): $weakCount');
    b.writeln('');
    for (final r in results) {
      b.writeln('Puerto ${r.port} - ${r.service} [${riskLabel(r.risk)}]');
      if (r.banner.isNotEmpty) b.writeln('  Versión/banner: ${r.banner}');
      if (r.why.isNotEmpty) b.writeln('  Problema: ${r.why}');
      if (r.fix.isNotEmpty) b.writeln('  Solución: ${r.fix}');
      b.writeln('');
    }
    b.writeln('Reporte generado con Nmapz. Escaneo realizado con autorización.');
    return b.toString();
  }
}

class ReportStore {
  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/nmapz_reports.json');
  }

  Future<List<Report>> loadAll() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final data = jsonDecode(await f.readAsString()) as List;
      final list = data
          .map((e) => Report.fromJson(e as Map<String, dynamic>))
          .toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<Report> reports) async {
    final f = await _file();
    await f.writeAsString(jsonEncode(reports.map((r) => r.toJson()).toList()));
  }

  Future<void> add(Report r) async {
    final all = await loadAll();
    all.insert(0, r);
    await _saveAll(all);
  }

  Future<void> delete(String id) async {
    final all = await loadAll();
    all.removeWhere((r) => r.id == id);
    await _saveAll(all);
  }
} 
