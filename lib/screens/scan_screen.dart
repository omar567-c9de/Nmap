import 'package:flutter/cupertino.dart';

import '../report_store.dart';
import '../scanner.dart';
import '../weak_ports.dart';

Color riskColor(Risk r) {
  switch (r) {
    case Risk.info:
      return CupertinoColors.systemGrey;
    case Risk.bajo:
      return CupertinoColors.systemBlue;
    case Risk.medio:
      return CupertinoColors.systemYellow;
    case Risk.alto:
      return CupertinoColors.systemOrange;
    case Risk.critico:
      return CupertinoColors.systemRed;
  }
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = TextEditingController(text: 'nmap -sV -F ');
  final _scanner = Scanner();
  final _store = ReportStore();

  bool _scanning = false;
  int _done = 0;
  int _total = 0;
  String? _error;
  List<ScanResult> _results = [];
  String _lastCommand = '';
  String _lastTarget = '';
  bool _saved = false;

  Future<void> _start() async {
    FocusScope.of(context).unfocus();
    final cmd = _controller.text.trim();

    ScanOptions opts;
    try {
      opts = parseCommand(cmd);
    } catch (e) {
      setState(() => _error = e.toString());
      return;
    }

    setState(() {
      _scanning = true;
      _error = null;
      _results = [];
      _done = 0;
      _total = opts.ports.length;
      _saved = false;
      _lastCommand = cmd;
      _lastTarget = opts.target;
    });

    final res = await _scanner.scan(opts, onProgress: (d, t) {
      if (mounted) setState(() => _done = d);
    });

    if (!mounted) return;
    setState(() {
      _results = res;
      _scanning = false;
    });
  }

  void _stop() {
    _scanner.cancel();
  }

  Future<void> _save() async {
    final report = Report(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      target: _lastTarget,
      command: _lastCommand,
      date: DateTime.now(),
      results: _results,
    );
    await _store.add(report);
    if (!mounted) return;
    setState(() => _saved = true);
  }

  void _showDetail(ScanResult r) {
    showCupertinoModalPopup(
      context: context,
      builder: (_) => CupertinoActionSheet(
        title: Text('Puerto ${r.port} - ${r.service}'),
        message: Text(
          '${riskLabel(r.risk)}\n\n'
          '${r.banner.isNotEmpty ? "Versión: ${r.banner}\n\n" : ""}'
          '${r.why.isNotEmpty ? "Problema: ${r.why}\n\n" : ""}'
          '${r.fix.isNotEmpty ? "Solución: ${r.fix}" : ""}',
        ),
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Nmapz'),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Escanea solo equipos tuyos o con autorización por escrito.',
              style: TextStyle(
                fontSize: 12,
                color: CupertinoColors.systemGrey,
              ),
            ),
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: _controller,
              placeholder: 'nmap -sV -p 22,80 192.168.1.1',
              autocorrect: false,
              enableSuggestions: false,
              padding: const EdgeInsets.all(14),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
            ),
            const SizedBox(height: 12),
            if (!_scanning)
              CupertinoButton.filled(
                onPressed: _start,
                child: const Text('Escanear'),
              )
            else
              CupertinoButton(
                color: CupertinoColors.systemRed,
                onPressed: _stop,
                child: const Text('Detener'),
              ),
            if (_scanning) ...[
              const SizedBox(height: 12),
              Text('Escaneando... $_done / $_total'),
              const SizedBox(height: 6),
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemGrey5.darkColor,
                  borderRadius: BorderRadius.circular(3),
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: _total == 0 ? 0 : _done / _total,
                  child: Container(
                    decoration: BoxDecoration(
                      color: CupertinoColors.systemGreen,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!,
                  style: const TextStyle(color: CupertinoColors.systemRed)),
            ],
            if (!_scanning && _results.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                '${_results.length} puertos abiertos',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final r in _results) _resultTile(r),
              const SizedBox(height: 12),
              CupertinoButton(
                color: CupertinoColors.systemGreen,
                onPressed: _saved ? null : _save,
                child: Text(_saved ? 'Reporte guardado ✓' : 'Guardar reporte'),
              ),
            ],
            if (!_scanning && _results.isEmpty && _total > 0 && _error == null)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Text('No se encontraron puertos abiertos.'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _resultTile(ScanResult r) {
    return GestureDetector(
      onTap: () => _showDetail(r),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: CupertinoColors.systemGrey6.darkColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 40,
              decoration: BoxDecoration(
                color: riskColor(r.risk),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r.port} - ${r.service}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  if (r.banner.isNotEmpty)
                    Text(r.banner,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: CupertinoColors.systemGrey)),
                ],
              ),
            ),
            Text(riskLabel(r.risk),
                style: TextStyle(
                    color: riskColor(r.risk),
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
          ],
        ),
      ),
    );
  }
} 
