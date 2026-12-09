import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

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

class Profile {
  final String name;
  final IconData icon;
  final String flags;
  final String desc;
  const Profile(this.name, this.icon, this.flags, this.desc);
}

const profiles = [
  Profile('Discreto', CupertinoIcons.eye, '-T1 -p 80,443',
      'Escanea solo los puertos web indicados, con ritmo muy lento. Sigue siendo un escaneo activo.'),
  Profile('Cauteloso', CupertinoIcons.moon, '-T2 -F',
      'Escanea los 100 puertos más comunes con un ritmo lento.'),
  Profile('Normal', CupertinoIcons.search, '-sV',
      'Puertos 1-1024 + conocidos, con versión del servicio.'),
  Profile('Agresivo', CupertinoIcons.flame, '-A',
      'En Nmapz amplía el escaneo a puertos 1-10000 e intenta leer banners; no equivale a todas las funciones de Nmap -A.'),
  Profile('Completo', CupertinoIcons.globe, '-p- -T4',
      'Los 65535 puertos. Tarda bastante.'),
  Profile('Solo débiles', CupertinoIcons.exclamationmark_triangle, '--weak',
      'Solo puertos riesgosos conocidos (SSH, Telnet, SMB, RDP...).'),
];

class CommandInfo {
  final String cmd;
  final String desc;
  const CommandInfo(this.cmd, this.desc);
}

const commandList = [
  CommandInfo('nmap 192.168.1.1', 'Escaneo normal: puertos 1-1024 y conocidos.'),
  CommandInfo('nmap -F 192.168.1.1', 'Rápido: los 100 puertos más comunes.'),
  CommandInfo('nmap -sV 192.168.1.1',
      'Detecta la versión del servicio leyendo su banner.'),
  CommandInfo('nmap -A 192.168.1.1',
      'Agresivo: puertos 1-10000, versión y velocidad alta.'),
  CommandInfo('nmap --weak 192.168.1.1',
      'Solo puertos débiles conocidos (exclusivo de Nmapz).'),
  CommandInfo('nmap -p 22 192.168.1.1', 'Escanea solo el puerto 22 (SSH).'),
  CommandInfo('nmap -p 22,80,443 192.168.1.1', 'Escanea puertos específicos.'),
  CommandInfo('nmap -p 1-1000 192.168.1.1', 'Escanea un rango de puertos.'),
  CommandInfo('nmap -p- 192.168.1.1', 'Escanea los 65535 puertos.'),
  CommandInfo('nmap --top-ports 20 192.168.1.1',
      'Escanea los N puertos más populares.'),
  CommandInfo('nmap -T0 192.168.1.1', 'Ritmo extremadamente lento; no garantiza invisibilidad.'),
  CommandInfo('nmap -T1 192.168.1.1', 'Ritmo muy lento; sigue siendo un escaneo activo.'),
  CommandInfo('nmap -T2 192.168.1.1', 'Cortés: lento, poca carga.'),
  CommandInfo('nmap -T3 192.168.1.1', 'Normal: velocidad por defecto.'),
  CommandInfo('nmap -T4 192.168.1.1', 'Rápido: para redes estables.'),
  CommandInfo('nmap -T5 192.168.1.1', 'Insano: el más rápido, puede fallar.'),
  CommandInfo('nmap -sV -T2 -p 22 192.168.1.1',
      'Intenta leer el banner del servicio en SSH con un ritmo lento.'),
];

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _target = TextEditingController();
  final _cmd = TextEditingController(text: 'nmap -sV ');
  final _scanner = Scanner();
  final _store = ReportStore();

  int? _selected = 2;
  bool _scanning = false;
  int _done = 0;
  int _total = 0;
  String? _error;
  String? _info;
  List<ScanResult> _results = [];
  String _lastCommand = '';
  String _lastTarget = '';
  bool _saved = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _target.addListener(_rebuildCommand);
  }

  void _rebuildCommand() {
    final i = _selected;
    if (i == null) return;
    _cmd.text = 'nmap ${profiles[i].flags} ${_target.text.trim()}';
  }

  void _pickProfile(int i) {
    setState(() => _selected = i);
    _rebuildCommand();
  }

  Future<void> _openCommands() async {
    final picked = await Navigator.of(context).push<String>(
      CupertinoPageRoute(builder: (_) => const CommandsScreen()),
    );
    if (picked != null && mounted) {
      setState(() {
        _selected = null;
        _cmd.text = picked;
      });
    }
  }

  Future<void> _start() async {
    FocusScope.of(context).unfocus();
    final cmd = _cmd.text.trim();

    ScanOptions opts;
    try {
      opts = parseCommand(cmd);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _info = null;
      });
      return;
    }

    setState(() {
      _scanning = true;
      _error = null;
      _info = null;
      _results = [];
      _done = 0;
      _total = opts.ports.length;
      _saved = false;
      _lastCommand = cmd;
      _lastTarget = opts.target;
    });

    try {
      final res = await _scanner.scan(opts, onProgress: (d, t) {
        if (mounted) setState(() => _done = d);
      });
      if (!mounted) return;
      setState(() {
        _results = res;
        _scanning = false;
        if (_done < _total) _info = 'Escaneo detenido. Resultados parciales.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _error = e.toString();
      });
    }
  }

  void _stop() {
    _scanner.cancel();
  }

  Future<void> _save() async {
    // Evita escrituras duplicadas por toques repetidos o durante un escaneo.
    if (_saving || _saved || _scanning || _results.isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final report = Report(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      target: _lastTarget,
      command: _lastCommand,
      date: DateTime.now(),
      results: List<ScanResult>.unmodifiable(_results),
    );

    try {
      await _store.add(report);
      if (!mounted) return;
      setState(() => _saved = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo guardar el reporte: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showDetail(ScanResult r) {
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text('Puerto ${r.port} - ${r.service}'),
        message: Text(
          '${riskLabel(r.risk)}\n\n'
          '${r.banner.isNotEmpty ? "Versión: ${r.banner}\n\n" : ""}'
          '${r.why.isNotEmpty ? "Problema: ${r.why}\n\n" : ""}'
          '${r.fix.isNotEmpty ? "Solución: ${r.fix}" : ""}',
        ),
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cerrar'),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scanner.cancel();
    _target.dispose();
    _cmd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Nmapz'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _openCommands,
          child: const Icon(CupertinoIcons.book),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Escanea solo equipos tuyos o con autorización por escrito.',
              style:
                  TextStyle(fontSize: 12, color: CupertinoColors.systemGrey),
            ),
            const SizedBox(height: 10),
            CupertinoTextField(
              controller: _target,
              placeholder: 'Objetivo: IP o dominio',
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              padding: const EdgeInsets.all(14),
              prefix: const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Icon(CupertinoIcons.scope,
                    size: 18, color: CupertinoColors.systemGrey),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Tipo de análisis',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < profiles.length; i++) _chip(i),
              ],
            ),
            if (_selected != null) ...[
              const SizedBox(height: 8),
              Text(profiles[_selected!].desc,
                  style: const TextStyle(
                      fontSize: 12, color: CupertinoColors.systemGrey)),
            ],
            const SizedBox(height: 14),
            const Text('Comando',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _cmd,
              placeholder: 'nmap -sV -p 22,80 192.168.1.1',
              autocorrect: false,
              enableSuggestions: false,
              padding: const EdgeInsets.all(14),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
              onChanged: (_) => setState(() => _selected = null),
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
                child: const Text('Detener',
                    style: TextStyle(color: CupertinoColors.white)),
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
                  widthFactor:
                      _total == 0 ? 0 : (_done / _total).clamp(0.0, 1.0),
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
            if (_info != null) ...[
              const SizedBox(height: 12),
              Text(_info!,
                  style: const TextStyle(color: CupertinoColors.systemOrange)),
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
                onPressed: (_saved || _saving) ? null : _save,
                child: Text(
                  _saved
                      ? 'Reporte guardado ✓'
                      : (_saving ? 'Guardando…' : 'Guardar reporte'),
                  style: const TextStyle(color: CupertinoColors.white),
                ),
              ),
            ],
            if (!_scanning &&
                _results.isEmpty &&
                _total > 0 &&
                _error == null &&
                _info == null)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Text('No se encontraron puertos abiertos.'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(int i) {
    final p = profiles[i];
    final on = _selected == i;
    return GestureDetector(
      onTap: _scanning ? null : () => _pickProfile(i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: on
              ? CupertinoColors.systemGreen
              : CupertinoColors.systemGrey6.darkColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(p.icon,
                size: 16,
                color: on ? CupertinoColors.white : CupertinoColors.systemGrey),
            const SizedBox(width: 6),
            Text(p.name,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: on ? CupertinoColors.white : null)),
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

class CommandsScreen extends StatefulWidget {
  const CommandsScreen({super.key});

  @override
  State<CommandsScreen> createState() => _CommandsScreenState();
}

class _CommandsScreenState extends State<CommandsScreen> {
  String? _copied;

  Future<void> _copy(String cmd) async {
    await Clipboard.setData(ClipboardData(text: cmd));
    if (!mounted) return;
    setState(() => _copied = cmd);
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('Comandos'),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Cambia 192.168.1.1 por tu objetivo. Toca Copiar o Usar.',
              style:
                  TextStyle(fontSize: 12, color: CupertinoColors.systemGrey),
            ),
            const SizedBox(height: 12),
            for (final c in commandList)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CupertinoColors.systemGrey6.darkColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.cmd,
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            color: CupertinoColors.systemGreen)),
                    const SizedBox(height: 4),
                    Text(c.desc, style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          minSize: 28,
                          onPressed: () => _copy(c.cmd),
                          child: Text(
                            _copied == c.cmd ? 'Copiado ✓' : 'Copiar',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        const SizedBox(width: 20),
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          minSize: 28,
                          onPressed: () => Navigator.pop(context, c.cmd),
                          child: const Text('Usar',
                              style: TextStyle(fontSize: 14)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
} 
