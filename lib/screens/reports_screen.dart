import 'package:flutter/cupertino.dart';
import 'package:share_plus/share_plus.dart';

import '../report_store.dart';
import '../weak_ports.dart';
import 'scan_screen.dart' show riskColor;

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _store = ReportStore();
  List<Report> _reports = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _store.loadAll();
    if (!mounted) return;
    setState(() {
      _reports = list;
      _loading = false;
    });
  }

  Future<void> _delete(Report r) async {
    await _store.delete(r.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Reportes'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _load,
          child: const Icon(CupertinoIcons.refresh),
        ),
      ),
      child: SafeArea(
        child: _loading
            ? const Center(child: CupertinoActivityIndicator())
            : _reports.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Aún no hay reportes.\nEscanea y toca "Guardar reporte".',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: CupertinoColors.systemGrey),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _reports.length,
                    itemBuilder: (_, i) => _tile(_reports[i]),
                  ),
      ),
    );
  }

  Widget _tile(Report r) {
    return GestureDetector(
      onTap: () async {
        await Navigator.of(context).push(
          CupertinoPageRoute(builder: (_) => ReportDetailScreen(report: r)),
        );
        _load();
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: CupertinoColors.systemGrey6.darkColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.target,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    r.date.toLocal().toString().substring(0, 16),
                    style: const TextStyle(
                        fontSize: 12, color: CupertinoColors.systemGrey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.results.length} abiertos · ${r.weakCount} débiles',
                    style: TextStyle(
                      fontSize: 13,
                      color: r.weakCount > 0
                          ? CupertinoColors.systemOrange
                          : CupertinoColors.systemGreen,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(CupertinoIcons.chevron_right,
                size: 18, color: CupertinoColors.systemGrey),
          ],
        ),
      ),
    );
  }
}

class ReportDetailScreen extends StatelessWidget {
  final Report report;
  const ReportDetailScreen({super.key, required this.report});

  Future<void> _share() async {
    await Share.share(report.toText(), subject: 'Reporte de seguridad - ${report.target}');
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: const Text('Eliminar reporte'),
        content: const Text('¿Seguro que quieres eliminarlo?'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ReportStore().delete(report.id);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: Text(report.target),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _share,
          child: const Icon(CupertinoIcons.share),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Comando: ${report.command}',
                style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: CupertinoColors.systemGrey)),
            const SizedBox(height: 4),
            Text(
              'Fecha: ${report.date.toLocal().toString().substring(0, 16)}',
              style: const TextStyle(
                  fontSize: 12, color: CupertinoColors.systemGrey),
            ),
            const SizedBox(height: 16),
            for (final r in report.results)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: CupertinoColors.systemGrey6.darkColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(
                    left: BorderSide(color: riskColor(r.risk), width: 5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${r.port} - ${r.service}',
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                        Text(riskLabel(r.risk),
                            style: TextStyle(
                                color: riskColor(r.risk),
                                fontWeight: FontWeight.bold,
                                fontSize: 12)),
                      ],
                    ),
                    if (r.banner.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Versión: ${r.banner}',
                          style: const TextStyle(fontSize: 12)),
                    ],
                    if (r.why.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Problema: ${r.why}',
                          style: const TextStyle(fontSize: 13)),
                    ],
                    if (r.fix.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Solución: ${r.fix}',
                          style: const TextStyle(
                              fontSize: 13,
                              color: CupertinoColors.systemGreen)),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 8),
            CupertinoButton.filled(
              onPressed: _share,
              child: const Text('Compartir reporte'),
            ),
            const SizedBox(height: 8),
            CupertinoButton(
              onPressed: () => _confirmDelete(context),
              child: const Text('Eliminar',
                  style: TextStyle(color: CupertinoColors.systemRed)),
            ),
          ],
        ),
      ),
    );
  }
} 
