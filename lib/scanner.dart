import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'weak_ports.dart';

class ScanResult {
  final int port;
  final String state; // open / closed / filtered
  final String service;
  final String banner;
  final Risk risk;
  final String why;
  final String fix;

  ScanResult({
    required this.port,
    required this.state,
    required this.service,
    required this.banner,
    required this.risk,
    required this.why,
    required this.fix,
  });

  Map<String, dynamic> toJson() => {
        'port': port,
        'state': state,
        'service': service,
        'banner': banner,
        'risk': riskLabel(risk),
        'why': why,
        'fix': fix,
      };

  factory ScanResult.fromJson(Map<String, dynamic> j) => ScanResult(
        port: j['port'],
        state: j['state'],
        service: j['service'],
        banner: j['banner'] ?? '',
        risk: Risk.values.firstWhere((r) => riskLabel(r) == j['risk'],
            orElse: () => Risk.info),
        why: j['why'] ?? '',
        fix: j['fix'] ?? '',
      );
}

class ScanOptions {
  final String target;
  final List<int> ports;
  final bool versionDetect; // -sV
  final Duration timeout;
  final int concurrency;

  ScanOptions({
    required this.target,
    required this.ports,
    this.versionDetect = false,
    this.timeout = const Duration(milliseconds: 1500),
    this.concurrency = 100,
  });
}

/// Convierte "80,443,1-100" en una lista de puertos.
List<int> parsePortSpec(String spec) {
  final out = <int>{};
  for (final part in spec.split(',')) {
    final p = part.trim();
    if (p.isEmpty) continue;
    if (p.contains('-')) {
      final r = p.split('-');
      final a = int.parse(r[0]);
      final b = int.parse(r[1]);
      for (var i = a; i <= b; i++) {
        if (i >= 1 && i <= 65535) out.add(i);
      }
    } else {
      final n = int.parse(p);
      if (n >= 1 && n <= 65535) out.add(n);
    }
  }
  return out.toList()..sort();
}

/// Interpreta un comando estilo nmap, por ejemplo:
///   nmap -sV -p 22,80,443 192.168.1.1
///   nmap -F 192.168.1.1
///   nmap --top-ports 20 -T4 192.168.1.1
ScanOptions parseCommand(String command) {
  final tokens = command.trim().split(RegExp(r'\s+'));
  if (tokens.isNotEmpty && tokens.first == 'nmap') tokens.removeAt(0);

  String? target;
  List<int>? ports;
  var sv = false;
  var timeout = const Duration(milliseconds: 1500);
  var conc = 100;

  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    switch (t) {
      case '-sV':
        sv = true;
        break;
      case '-sT':
        break;
      case '-F':
        ports = fastPorts();
        break;
      case '-p':
        i++;
        if (i >= tokens.length) throw 'Falta el valor de -p';
        ports = t == '-p' && tokens[i] == '-'
            ? List.generate(65535, (n) => n + 1)
            : parsePortSpec(tokens[i]);
        break;
      case '--top-ports':
        i++;
        if (i >= tokens.length) throw 'Falta el valor de --top-ports';
        ports = topPorts.take(int.parse(tokens[i])).toList();
        break;
      case '-T2':
        timeout = const Duration(milliseconds: 3000);
        conc = 30;
        break;
      case '-T3':
        timeout = const Duration(milliseconds: 1500);
        conc = 100;
        break;
      case '-T4':
        timeout = const Duration(milliseconds: 800);
        conc = 200;
        break;
      case '-T5':
        timeout = const Duration(milliseconds: 400);
        conc = 400;
        break;
      default:
        if (t.startsWith('-')) {
          throw 'Opción no soportada: $t';
        }
        target = t;
    }
  }

  if (target == null) throw 'Falta el objetivo (IP o dominio)';
  return ScanOptions(
    target: target,
    ports: ports ?? topPorts.take(1000).toList(),
    versionDetect: sv,
    timeout: timeout,
    concurrency: conc,
  );
}

class Scanner {
  bool _cancelled = false;
  void cancel() => _cancelled = true;

  Future<List<ScanResult>> scan(
    ScanOptions o, {
    void Function(int done, int total)? onProgress,
  }) async {
    _cancelled = false;
    final results = <ScanResult>[];
    var done = 0;
    final total = o.ports.length;
    var index = 0;

    Future<void> worker() async {
      while (!_cancelled) {
        if (index >= o.ports.length) return;
        final port = o.ports[index++];
        final r = await _probe(o, port);
        if (r != null) results.add(r);
        done++;
        onProgress?.call(done, total);
      }
    }

    await Future.wait(List.generate(o.concurrency, (_) => worker()));
    results.sort((a, b) => a.port.compareTo(b.port));
    return results;
  }

  Future<ScanResult?> _probe(ScanOptions o, int port) async {
    Socket? s;
    try {
      s = await Socket.connect(o.target, port, timeout: o.timeout);
    } on SocketException {
      return null; // cerrado o filtrado: no lo mostramos
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    }

    var banner = '';
    if (o.versionDetect) {
      banner = await _grabBanner(s, port);
    }
    s.destroy();

    final info = lookupPort(port);
    return ScanResult(
      port: port,
      state: 'open',
      service: info?.service ?? 'desconocido',
      banner: banner,
      risk: info?.risk ?? Risk.info,
      why: info?.why ?? '',
      fix: info?.fix ?? '',
    );
  }

  Future<String> _grabBanner(Socket s, int port) async {
    try {
      final completer = Completer<String>();
      final buf = StringBuffer();
      final sub = s.listen(
        (data) {
          buf.write(latin1.decode(data, allowInvalid: true));
          if (!completer.isCompleted) completer.complete(buf.toString());
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(buf.toString());
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(buf.toString());
        },
      );

      // Servicios web no hablan primero: les mandamos una petición.
      if ([80, 8080, 8000, 8008, 8081, 8888].contains(port)) {
        s.write('HEAD / HTTP/1.0\r\n\r\n');
      }

      final text = await completer.future
          .timeout(const Duration(seconds: 2), onTimeout: () => buf.toString());
      await sub.cancel();

      final clean = text
          .replaceAll(RegExp(r'[^\x20-\x7E\r\n]'), '')
          .split(RegExp(r'[\r\n]+'))
          .where((l) => l.trim().isNotEmpty)
          .take(3)
          .join(' | ');
      return clean.length > 160 ? clean.substring(0, 160) : clean;
    } catch (_) {
      return '';
    }
  }
} 
