import 'dart:io';

class _PolicyInfo {
  final String policyName;
  final String table;
  final String filename;
  final bool hasNakedAuthUid;
  final bool isPermissiveWrite;

  const _PolicyInfo({
    required this.policyName,
    required this.table,
    required this.filename,
    required this.hasNakedAuthUid,
    required this.isPermissiveWrite,
  });
}

void main() {
  final migrationsDir = Directory('supabase/migrations');
  final files = migrationsDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final tablesCreated = <String>{};
  final tablesDropped = <String>{};
  final tablesRlsEnabled = <String>{};
  // Prati EFEKTIVNO (trenutno aktivno) stanje funkcija i polisa kroz hronološke migracije.
  final activePolicies = <String, _PolicyInfo>{};
  final securityDefiners = <String, ({String file, bool hasSearchPath})>{};

  for (final file in files) {
    final content = file.readAsStringSync();
    final filename = file.uri.pathSegments.last;

    // 1. Kreiranje i brisanje tabela
    final tableMatches = RegExp(
      r'CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:public\.)?([a-z0-9_]+)\s*\(',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in tableMatches) {
      final tbl = m.group(1)!.toLowerCase();
      tablesCreated.add(tbl);
      tablesDropped.remove(tbl);
    }

    final dropTableMatches = RegExp(
      r'DROP\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:public\.)?([a-z0-9_]+)',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in dropTableMatches) {
      final tbl = m.group(1)!.toLowerCase();
      tablesDropped.add(tbl);
      activePolicies.removeWhere((key, value) => value.table == tbl);
    }

    // 2. ALTER TABLE ... ENABLE ROW LEVEL SECURITY
    final rlsMatches = RegExp(
      r'ALTER\s+TABLE\s+(?:ONLY\s+)?(?:public\.)?([a-z0-9_]+)\s+ENABLE\s+ROW\s+LEVEL\s+SECURITY',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in rlsMatches) {
      tablesRlsEnabled.add(m.group(1)!.toLowerCase());
    }

    // 3. DROP FUNCTION & CREATE [OR REPLACE] FUNCTION ... SECURITY DEFINER
    final dropFuncMatches = RegExp(
      r'DROP\s+FUNCTION\s+(?:IF\s+EXISTS\s+)?(?:public\.)?([a-z0-9_]+)\s*\(',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in dropFuncMatches) {
      securityDefiners.remove(m.group(1)!.toLowerCase());
    }

    final funcBlocks = content.split(
      RegExp(r'CREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION', caseSensitive: false),
    );
    for (var i = 1; i < funcBlocks.length; i++) {
      final block = funcBlocks[i];
      final nameMatch = RegExp(
        r'^\s*(?:public\.)?([a-z0-9_]+)\s*\(',
        caseSensitive: false,
      ).firstMatch(block);
      final fnName =
          nameMatch != null ? nameMatch.group(1)!.toLowerCase() : 'unknown';
      if (block.toUpperCase().contains('SECURITY DEFINER')) {
        final hasSearchPath =
            RegExp(r'SET\s+search_path\s*=', caseSensitive: false)
                .hasMatch(block);
        securityDefiners[fnName] = (file: filename, hasSearchPath: hasSearchPath);
      } else {
        // Ako je funkcija prebačena na SECURITY INVOKER, ukloni iz mape
        securityDefiners.remove(fnName);
      }
    }

    // 4. DROP POLICY & CREATE POLICY (podržava i navodnike sa razmacima)
    final dropPolicyMatches = RegExp(
      r'DROP\s+POLICY\s+(?:IF\s+EXISTS\s+)?(?:"([^"]+)"|([a-z0-9_]+))\s+ON\s+(?:public\.)?([a-z0-9_]+)',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in dropPolicyMatches) {
      final pName = (m.group(1) ?? m.group(2))!.toLowerCase();
      final table = m.group(3)!.toLowerCase();
      activePolicies.remove('$table::$pName');
    }

    final policyMatches = RegExp(
      r'CREATE\s+POLICY\s+(?:"([^"]+)"|([a-z0-9_]+))\s+ON\s+(?:public\.)?([a-z0-9_]+)([\s\S]*?);',
      caseSensitive: false,
    ).allMatches(content);
    for (final m in policyMatches) {
      final policyName = (m.group(1) ?? m.group(2))!;
      final table = m.group(3)!.toLowerCase();
      final body = m.group(4)!;

      final hasNakedAuthUid = RegExp(
        r'(?<!\(\s*select\s+)auth\.uid\(\)',
        caseSensitive: false,
      ).hasMatch(body);
      final isWrite = RegExp(
        r'FOR\s+(ALL|INSERT|UPDATE|DELETE)',
        caseSensitive: false,
      ).hasMatch(body);
      final isPermissiveTrue = RegExp(
        r'(USING|WITH\s+CHECK)\s*\(\s*true\s*\)',
        caseSensitive: false,
      ).hasMatch(body);

      activePolicies['$table::${policyName.toLowerCase()}'] = _PolicyInfo(
        policyName: policyName,
        table: table,
        filename: filename,
        hasNakedAuthUid: hasNakedAuthUid,
        isPermissiveWrite: isWrite && isPermissiveTrue,
      );
    }
  }

  final liveTables = tablesCreated.difference(tablesDropped);
  final missingRls = liveTables.difference(tablesRlsEnabled);
  final securityDefinersWithoutSearchPath = securityDefiners.entries
      .where((e) => !e.value.hasSearchPath)
      .map((e) => '${e.key} in ${e.value.file}')
      .toList();
  final permissiveWritePolicies = activePolicies.values
      .where((p) => p.isPermissiveWrite)
      .map((p) => '${p.policyName} ON ${p.table} (${p.filename}): write with (true)')
      .toList();
  final nakedAuthUidPolicies = activePolicies.values
      .where((p) => p.hasNakedAuthUid)
      .map((p) => '${p.policyName} ON ${p.table} in ${p.filename}')
      .toList();

  stdout.writeln('=== RLS & DATABASE SECURITY AUDIT (EFFECTIVE LIVE STATE) ===\n');

  stdout.writeln('1. TABLES WITHOUT RLS:');
  if (missingRls.isEmpty) {
    stdout.writeln(
        '  [PASS] All ${liveTables.length} active tables have RLS explicitly enabled.');
  } else {
    for (final t in missingRls) {
      stdout.writeln('  [FAIL] Table "$t" has NO "ENABLE ROW LEVEL SECURITY" found!');
    }
  }

  stdout.writeln('\n2. SECURITY DEFINER FUNCTIONS MISSING "SET search_path":');
  if (securityDefinersWithoutSearchPath.isEmpty) {
    stdout.writeln(
        '  [PASS] All ${securityDefiners.length} active SECURITY DEFINER functions specify search_path.');
  } else {
    stdout.writeln(
        '  Found ${securityDefinersWithoutSearchPath.length} functions without explicit search_path:');
    for (final s in securityDefinersWithoutSearchPath) {
      stdout.writeln('  - $s');
    }
  }

  stdout.writeln('\n3. RLS POLICIES WITH PERMISSIVE WRITES (USING/WITH CHECK true):');
  if (permissiveWritePolicies.isEmpty) {
    stdout.writeln('  [PASS] No permissive write policies found.');
  } else {
    for (final p in permissiveWritePolicies) {
      stdout.writeln('  - $p');
    }
  }

  stdout.writeln(
      '\n4. ACTIVE RLS POLICIES WITH NAKED auth.uid() (Performance recommendation: (select auth.uid())):');
  if (nakedAuthUidPolicies.isEmpty) {
    stdout.writeln(
        '  [PASS] All ${activePolicies.length} active policies use InitPlan (SELECT auth.uid()).');
  } else {
    stdout.writeln(
        '  Found ${nakedAuthUidPolicies.length} active policy definitions with naked auth.uid():');
    for (final p in nakedAuthUidPolicies) {
      stdout.writeln('  - $p');
    }
  }
}
