import 'package:flutter/cupertino.dart';

import 'screens/reports_screen.dart';
import 'screens/scan_screen.dart';

void main() {
  runApp(const NmapzApp());
}

class NmapzApp extends StatelessWidget {
  const NmapzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const CupertinoApp(
      title: 'Nmapz',
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: CupertinoColors.systemGreen,
      ),
      home: RootTabs(),
    );
  }
}

class RootTabs extends StatelessWidget {
  const RootTabs({super.key});

  @override
  Widget build(BuildContext context) {
    return CupertinoTabScaffold(
      tabBar: CupertinoTabBar(
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.wifi),
            label: 'Escanear',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.doc_text),
            label: 'Reportes',
          ),
        ],
      ),
      tabBuilder: (context, index) {
        return CupertinoTabView(
          builder: (context) =>
              index == 0 ? const ScanScreen() : const ReportsScreen(),
        );
      },
    );
  }
} 
