// Base de datos de puertos conocidos y su nivel de riesgo.

enum Risk { info, bajo, medio, alto, critico }

String riskLabel(Risk r) {
  switch (r) {
    case Risk.info:
      return 'INFO';
    case Risk.bajo:
      return 'BAJO';
    case Risk.medio:
      return 'MEDIO';
    case Risk.alto:
      return 'ALTO';
    case Risk.critico:
      return 'CRÍTICO';
  }
}

class PortInfo {
  final int port;
  final String service;
  final Risk risk;
  final String why; // por qué es débil
  final String fix; // cómo corregirlo

  const PortInfo(this.port, this.service, this.risk, this.why, this.fix);
}

const Map<int, PortInfo> knownPorts = {
  21: PortInfo(21, 'FTP', Risk.alto,
      'Transmite usuario y contraseña sin cifrar. Suele permitir acceso anónimo.',
      'Usar SFTP/FTPS y desactivar el acceso anónimo.'),
  22: PortInfo(22, 'SSH', Risk.medio,
      'Seguro si está bien configurado, pero es objetivo de fuerza bruta.',
      'Usar llaves en vez de contraseña, desactivar root y limitar por IP.'),
  23: PortInfo(23, 'Telnet', Risk.critico,
      'Todo viaja en texto plano, incluyendo contraseñas.',
      'Desactivar Telnet y usar SSH.'),
  25: PortInfo(25, 'SMTP', Risk.medio,
      'Puede permitir relay abierto y envío de spam.',
      'Exigir autenticación y desactivar el open relay.'),
  53: PortInfo(53, 'DNS', Risk.medio,
      'Puede permitir transferencias de zona o amplificación DDoS.',
      'Restringir transferencias de zona y consultas recursivas.'),
  80: PortInfo(80, 'HTTP', Risk.bajo,
      'Tráfico web sin cifrar.',
      'Redirigir todo a HTTPS.'),
  110: PortInfo(110, 'POP3', Risk.alto,
      'Credenciales de correo sin cifrar.',
      'Usar POP3S (995).'),
  111: PortInfo(111, 'RPCbind', Risk.alto,
      'Expone servicios RPC/NFS y facilita el reconocimiento.',
      'Cerrar el puerto si no se usa.'),
  135: PortInfo(135, 'MS-RPC', Risk.alto,
      'Servicio de Windows muy atacado.',
      'Bloquear en el firewall desde Internet.'),
  139: PortInfo(139, 'NetBIOS', Risk.alto,
      'Filtra información de la red y permite compartir archivos.',
      'Desactivar NetBIOS y bloquear en el firewall.'),
  143: PortInfo(143, 'IMAP', Risk.medio,
      'Credenciales de correo sin cifrar.',
      'Usar IMAPS (993).'),
  161: PortInfo(161, 'SNMP', Risk.alto,
      'Comunidades por defecto (public/private) exponen la configuración.',
      'Usar SNMPv3 y cambiar las comunidades.'),
  389: PortInfo(389, 'LDAP', Risk.medio,
      'Consultas sin cifrar y posible acceso anónimo.',
      'Usar LDAPS (636) y desactivar bind anónimo.'),
  443: PortInfo(443, 'HTTPS', Risk.info,
      'Web cifrada. Revisar versión de TLS y certificado.',
      'Usar TLS 1.2 o superior y certificados válidos.'),
  445: PortInfo(445, 'SMB', Risk.critico,
      'Vulnerable a ataques como EternalBlue y ransomware.',
      'Bloquear desde Internet, actualizar y desactivar SMBv1.'),
  1433: PortInfo(1433, 'MS-SQL', Risk.alto,
      'Base de datos expuesta, objetivo de fuerza bruta.',
      'No exponer a Internet; usar VPN o firewall.'),
  1521: PortInfo(1521, 'Oracle DB', Risk.alto,
      'Base de datos expuesta.',
      'Restringir el acceso por IP.'),
  2049: PortInfo(2049, 'NFS', Risk.alto,
      'Puede exportar carpetas sin autenticación.',
      'Restringir exportaciones por IP.'),
  3306: PortInfo(3306, 'MySQL', Risk.alto,
      'Base de datos expuesta, objetivo de fuerza bruta.',
      'No exponer a Internet; usar VPN o firewall.'),
  3389: PortInfo(3389, 'RDP', Risk.critico,
      'Escritorio remoto: fuerza bruta y vulnerabilidades como BlueKeep.',
      'Usar VPN, activar NLA y MFA.'),
  5432: PortInfo(5432, 'PostgreSQL', Risk.alto,
      'Base de datos expuesta.',
      'Restringir el acceso por IP.'),
  5900: PortInfo(5900, 'VNC', Risk.critico,
      'Control remoto con contraseñas débiles o ausentes.',
      'Usar VPN o túnel SSH y contraseñas fuertes.'),
  6379: PortInfo(6379, 'Redis', Risk.critico,
      'Suele estar sin autenticación y permite tomar el servidor.',
      'Activar contraseña y enlazar solo a localhost.'),
  8080: PortInfo(8080, 'HTTP-Alt', Risk.bajo,
      'Paneles de administración o proxys a veces expuestos.',
      'Revisar qué hay detrás y proteger con login.'),
  9200: PortInfo(9200, 'Elasticsearch', Risk.critico,
      'Suele estar sin autenticación y filtra datos.',
      'Activar seguridad y no exponer a Internet.'),
  11211: PortInfo(11211, 'Memcached', Risk.alto,
      'Sin autenticación y usado en ataques de amplificación.',
      'Enlazar a localhost y bloquear UDP.'),
  27017: PortInfo(27017, 'MongoDB', Risk.critico,
      'Históricamente expuesto sin contraseña.',
      'Activar autenticación y restringir por IP.'),
};

// Puertos ordenados por popularidad (para --top-ports N y -F).
const List<int> topPorts = [
  80, 443, 22, 21, 25, 3389, 110, 445, 139, 143, 53, 135, 3306, 8080, 1723,
  111, 995, 993, 5900, 1025, 587, 8888, 199, 1720, 465, 548, 113, 81, 6001,
  10000, 514, 5060, 179, 1026, 2000, 8443, 8000, 32768, 554, 26, 1433, 49152,
  2001, 515, 8008, 49154, 1027, 5666, 646, 5000, 5631, 631, 49153, 8081, 2049,
  88, 79, 5800, 106, 2121, 1110, 49155, 6000, 513, 990, 5357, 49156, 543, 544,
  5101, 144, 7, 389, 8009, 9100, 5432, 6379, 9200, 11211, 27017, 23, 161,
];

PortInfo? lookupPort(int port) => knownPorts[port];

// Puertos del escaneo rápido (-F): los 100 más comunes.
List<int> fastPorts() => topPorts.take(100).toList(); 
