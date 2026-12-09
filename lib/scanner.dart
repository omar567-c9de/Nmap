import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'weak_ports.dart';

class ScanResult {
  final int port;
  final String state;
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
  final bool versionDetect;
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

List<int> _range(int a, int b) => List.generate(b - a + 1, (i) => a + i);

List<int> _merge(Iterable<int> a, Iterable<int> b) =>
    ({...a, ...b}.toList()..sort());

List<int> defaultPorts() =>
    _merge(_range(1, 1024), [...topPorts, ...knownPorts.keys]);

List<int> aggressivePorts() =>
    _merge(_range(1, 10000), [...topPorts, ...knownPorts.keys]);

/// Convierte "80,443,1-100" en una lista de puertos.
/// Los rangos se limitan a 1-65535 ANTES de recorrerlos.
List<int> parsePortSpec(String spec) {
  final out = <int>{};
  for (final part in spec.split(',')) {
    final p = part.trim();
    if (p.isEmpty) continue;
    if (p.contains('-')) {
      final r = p.split('-');
      if (r.length != 2) throw 'Rango inválido: $p';
      final a = int.tryParse(r[0]);
      final b = int.tryParse(r[1]);
      if (a == null || b == null) throw 'Rango inválido: $p';
      if (a > b) throw 'Rango inválido: $p';
      final from = a < 1 ? 1 : a;
      final to = b > 65535 ? 65535 : b;
      for (var i = from; i <= to; i++) {
        out.add(i);
      }
    } else {
      final n = int.tryParse(p);
      if (n == null) throw 'Puerto inválido: $p';
      if (n >= 1 && n <= 65535) out.add(n);
    }
  }
  if (out.isEmpty) throw 'No hay puertos válidos';
  return out.toList()..sort();
}

/// Interpreta comandos estilo nmap. Soporta:
///   -sV            detectar versión (lee el banner del servicio)
///   -A             agresivo de Nmapz: -sV + puertos 1-10000 + velocidad alta
///                  (NO incluye detección de SO ni scripts NSE)
///   --weak         solo puertos de riesgo conocidos (exclusivo de Nmapz)
///   -F             rápido (100 puertos)
///   -p 22,80 / -p- puertos específicos / todos
///   --top-ports N
///   -T0 ... -T5    velocidad
///   -sT -Pn --open se aceptan (la app ya usa conexión TCP sin ping previo)
ScanOptions parseCommand(String command) {
  final tokens = command
      .trim()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isNotEmpty && tokens.first == 'nmap') tokens.removeAt(0);

  String? target;
  List<int>? ports;
  var sv = false;
  var aggressive = false;
  int? timing;

  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    if (t == '-sV') {
      sv = true;
    } else if (t == '-A') {
      aggressive = true;
    } else if (t == '--weak') {
      ports = knownPorts.keys.toList()..sort();
      sv = true;
    } else if (t == '-F') {
      ports = fastPorts();
    } else if (t == '-p-') {
      ports = _range(1, 65535);
    } else if (t == '-p') {
      i++;
      if (i >= tokens.length) throw 'Falta el valor de -p';
      ports = tokens[i] == '-' ? _range(1, 65535) : parsePortSpec(tokens[i]);
    } else if (t.startsWith('-p') && t.length > 2) {
      ports = parsePortSpec(t.substring(2));
    } else if (t == '--top-ports') {
      i++;
      if (i >= tokens.length) throw 'Falta el valor de --top-ports';
      final n = int.tryParse(tokens[i]);
      if (n == null || n < 1) throw 'Valor inválido en --top-ports';
      ports = topPorts.take(n).toList()..sort();
    } else if (RegExp(r'^-T[0-5]$').hasMatch(t)) {
      timing = int.parse(t[2]);
    } else if (['-sT', '-Pn', '--open'].contains(t)) {
      // aceptados: coinciden con lo que la app ya hace
    } else if (t.startsWith('-')) {
      throw 'Opción no soportada: $t';
    } else {
      target = t;
    }
  }

  if (target == null) throw 'Falta el objetivo (IP o dominio)';

  if (aggressive) {
    sv = true;
    ports ??= aggressivePorts();
  }
  ports ??= defaultPorts();
  timing ??= aggressive ? 4 : 3;

  const timeouts = [8000, 5000, 3000, 1500, 800, 400];
  const conc = [5, 10, 30, 100, 150, 250];

  return ScanOptions(
    target: target,
    ports: ports,
    versionDetect: sv,
    timeout: Duration(milliseconds: timeouts[timing]),
    concurrency: conc[timing],
  );
}

class Scanner {
  bool _cancelled = false;
  final Set<ConnectionTask<Socket>> _tasks = {};
  final Set<Socket> _sockets = {};

  /// Cancela YA: corta todas las conexiones en curso.
  void cancel() {
    _cancelled = true;
    for (final t in _tasks.toList()) {
      try {
        t.cancel();
      } catch (_) {}
    }
    for (final s in _sockets.toList()) {
      try {
        s.destroy();
      } catch (_) {}
    }
  }

  Future<List<ScanResult>> scan(
    ScanOptions o, {
    void Function(int done, int total)? onProgress,
  }) async {
    _cancelled = false;

    final List<InternetAddress> addrs;
    try {
      addrs = await InternetAddress.lookup(o.target);
    } catch (_) {
      throw 'No se pudo resolver "${o.target}". Revisa la IP o el dominio.';
    }
    if (addrs.isEmpty) throw 'No se pudo resolver "${o.target}".';
    final addr = addrs.first;

    final results = <ScanResult>[];
    final total = o.ports.length;
    var done = 0;
    var index = 0;
    final sw = Stopwatch()..start();
    var lastTick = 0;

    void tick() {
      done++;
      if (onProgress == null) return;
      if (sw.elapsedMilliseconds - lastTick >= 150 || done == total) {
        lastTick = sw.elapsedMilliseconds;
        onProgress(done, total);
      }
    }

    Future<void> worker() async {
      while (!_cancelled && index < o.ports.length) {
        final port = o.ports[index++];
        final r = await _probe(o, addr, port);
        if (r != null) results.add(r);
        tick();
      }
    }

    final workers = o.concurrency < total ? o.concurrency : total;
    await Future.wait(List.generate(workers, (_) => worker()));
    results.sort((a, b) => a.port.compareTo(b.port));
    return results;
  }

  Future<ScanResult?> _probe(
      ScanOptions o, InternetAddress addr, int port) async {
    if (_cancelled) return null;

    ConnectionTask<Socket>? task;
    Socket? s;
    try {
      task = await Socket.startConnect(addr, port);
      _tasks.add(task);
      final t = task;
      s = await task.socket.timeout(o.timeout, onTimeout: () {
        t.cancel();
        throw TimeoutException('timeout');
      });
    } catch (_) {
      return null;
    } finally {
      if (task != null) _tasks.remove(task);
    }

    if (_cancelled) {
      s.destroy();
      return null;
    }

    _sockets.add(s);
    var banner = '';
    try {
      if (o.versionDetect) banner = await _grabBanner(s, port);
    } finally {
      _sockets.remove(s);
      s.destroy();
    }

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
        cancelOnError: true,
      );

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
