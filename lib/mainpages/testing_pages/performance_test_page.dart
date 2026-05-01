import 'package:flutter/material.dart';
import 'package:kivomotion/mainpages/home_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../global_data.dart';

// ─────────────────────────────────────────────
// SHARED TEST CONFIG MAP
// Each entry drives both the list row AND the detail page.
// ─────────────────────────────────────────────

const _blue = Color(0xFF4A90E2);
const _green = Color(0xFF34C759);
const _purple = Color(0xFFAF52DE);
const _indigo = Color(0xFF5E5CE6);

/// A single source of truth for every test.
/// Add 'bilateral: true' for ROM tests that show L vs R.
final Map<String, Map<String, dynamic>> testConfigs = {
  // ── Jump Tests ──────────────────────────────
  'Vertical Jump': {
    'icon': Icons.arrow_upward_rounded,
    'iconColor': _blue,
    'subtitle': 'Jump Test',
    'value': '68.4',
    'unit': 'cm',
    'unitFull': 'centimetres',
    'heroLabel': 'Personal Best',
    'heroChange': '↑ +3.2 cm vs last test',
    'heroGradient': [_blue, Color(0xFF357ABD)],
    'btnLabel': 'Start Jump Test',
    'history': [
      {'date': 'Mon 24 Feb', 'time': '9:14 AM', 'val': '68.4 cm', 'tag': 'PR'},
      {'date': 'Thu 20 Feb', 'time': '4:32 PM', 'val': '65.2 cm', 'tag': '+1.1'},
      {'date': 'Mon 17 Feb', 'time': '8:55 AM', 'val': '64.1 cm'},
      {'date': 'Fri 14 Feb', 'time': '3:10 PM', 'val': '62.8 cm'},
    ],
  },
  'Squat Jump': {
    'icon': Icons.fitness_center,
    'iconColor': _blue,
    'subtitle': 'Jump Test',
    'value': '54.2',
    'unit': 'cm',
    'unitFull': 'centimetres',
    'heroLabel': 'Personal Best',
    'heroChange': '↑ +1.8 cm vs last test',
    'heroGradient': [_blue, Color(0xFF357ABD)],
    'btnLabel': 'Start Jump Test',
    'history': [
      {'date': 'Mon 24 Feb', 'time': '9:20 AM', 'val': '54.2 cm', 'tag': 'PR'},
      {'date': 'Mon 17 Feb', 'time': '9:05 AM', 'val': '52.4 cm', 'tag': '+0.9'},
      {'date': 'Mon 10 Feb', 'time': '8:50 AM', 'val': '51.5 cm'},
    ],
  },
  'Reactive Strength': {
    'icon': Icons.loop_rounded,
    'iconColor': _blue,
    'subtitle': 'Jump Test',
    'value': '1.42',
    'unit': 'RSI',
    'unitFull': 'RSI score',
    'heroLabel': 'Personal Best',
    'heroChange': '↑ +0.08 vs last test',
    'heroGradient': [_blue, Color(0xFF357ABD)],
    'btnLabel': 'Start Jump Test',
    'history': [
      {'date': 'Mon 3 Feb',  'time': '9:30 AM', 'val': '1.42 RSI', 'tag': 'PR'},
      {'date': 'Mon 27 Jan', 'time': '9:10 AM', 'val': '1.34 RSI', 'tag': '+0.05'},
      {'date': 'Mon 20 Jan', 'time': '9:00 AM', 'val': '1.29 RSI'},
    ],
  },

  // ── Sprint Tests ─────────────────────────────
  '10m Sprint': {
    'icon': Icons.bolt,
    'iconColor': _green,
    'subtitle': 'Sprint Test',
    'value': '1.74',
    'unit': 's',
    'unitFull': 'seconds',
    'heroLabel': 'Personal Best',
    'heroChange': '↓ −0.06 s vs last test',
    'heroGradient': [_green, Color(0xFF30B350)],
    'btnLabel': 'Start Sprint Test',
    'history': [
      {'date': 'Thu 27 Feb', 'time': '10:02 AM', 'val': '1.74 s', 'tag': 'PR'},
      {'date': 'Mon 24 Feb', 'time': '9:18 AM',  'val': '1.80 s', 'tag': '−0.02'},
      {'date': 'Fri 21 Feb', 'time': '4:45 PM',  'val': '1.82 s'},
    ],
  },
  '30m Sprint': {
    'icon': Icons.directions_run,
    'iconColor': _green,
    'subtitle': 'Sprint Test',
    'value': '4.01',
    'unit': 's',
    'unitFull': 'seconds',
    'heroLabel': 'Personal Best',
    'heroChange': '↓ −0.12 s vs last test',
    'heroGradient': [_green, Color(0xFF30B350)],
    'btnLabel': 'Start Sprint Test',
    'history': [
      {'date': 'Thu 27 Feb', 'time': '10:10 AM', 'val': '4.01 s', 'tag': 'PR'},
      {'date': 'Mon 24 Feb', 'time': '9:25 AM',  'val': '4.13 s', 'tag': '−0.05'},
      {'date': 'Fri 21 Feb', 'time': '4:50 PM',  'val': '4.18 s'},
    ],
  },
  '505 Agility': {
    'icon': Icons.swap_horiz,
    'iconColor': _green,
    'subtitle': 'Agility Test',
    'value': '2.36',
    'unit': 's',
    'unitFull': 'seconds',
    'heroLabel': 'Personal Best',
    'heroChange': '↓ −0.08 s vs last test',
    'heroGradient': [_green, Color(0xFF30B350)],
    'btnLabel': 'Start Agility Test',
    'history': [
      {'date': 'Mon 17 Feb', 'time': '9:40 AM', 'val': '2.36 s', 'tag': 'PR'},
      {'date': 'Mon 10 Feb', 'time': '9:22 AM', 'val': '2.44 s', 'tag': '−0.04'},
      {'date': 'Mon 3 Feb',  'time': '9:15 AM', 'val': '2.48 s'},
    ],
  },

  // ── ROM – Lower Body ─────────────────────────
  'Straight Leg Raise': {
    'icon': Icons.accessibility_new,
    'iconColor': _indigo,
    'subtitle': 'Hamstring Flexibility · Bilateral',
    'value': '78° / 76°',
    'unit': 'deg',
    'unitFull': 'left leg (best side)',
    'heroLabel': 'Last Test · Personal Best',
    'heroChange': '↑ +4° vs last test',
    'heroGradient': [_indigo, _purple],
    'btnLabel': 'Start SLR Test',
    'bilateral': true,
    'leftVal': '78°',
    'rightVal': '76°',
    'symmetry': 0.97,
    'symmetryLabel': '97% ✓',
    'symmetryColor': _green,
    'history': [
      {'date': 'Mon 24 Feb', 'time': '9:30 AM', 'val': '78° / 76°', 'tag': 'PR'},
      {'date': 'Mon 17 Feb', 'time': '9:12 AM', 'val': '74° / 72°', 'tag': '+2°'},
      {'date': 'Mon 10 Feb', 'time': '9:05 AM', 'val': '72° / 72°'},
    ],
  },
  'Hip Internal Rotation': {
    'icon': Icons.rotate_left,
    'iconColor': _indigo,
    'subtitle': 'Hip Mobility · Bilateral',
    'value': '38° / 42°',
    'unit': 'deg',
    'unitFull': 'average both sides',
    'heroLabel': 'Internal Rotation · Last Test',
    'heroChange': '↑ +3° vs last test',
    'heroGradient': [_indigo, _purple],
    'btnLabel': 'Start Hip Rotation Test',
    'bilateral': true,
    'leftVal': '38°',
    'rightVal': '42°',
    'symmetry': 0.90,
    'symmetryLabel': '90% △',
    'symmetryColor': Color(0xFFFF9500),
    'history': [
      {'date': 'Mon 24 Feb', 'time': '9:35 AM', 'val': '38° / 42°', 'tag': 'PR'},
      {'date': 'Mon 17 Feb', 'time': '9:18 AM', 'val': '36° / 40°', 'tag': '+2°'},
      {'date': 'Mon 10 Feb', 'time': '9:10 AM', 'val': '34° / 38°'},
    ],
  },
  'Hip External Rotation': {
    'icon': Icons.rotate_right,
    'iconColor': _indigo,
    'subtitle': 'Hip Mobility · Bilateral',
    'value': '44° / 46°',
    'unit': 'deg',
    'unitFull': 'average both sides',
    'heroLabel': 'External Rotation · Last Test',
    'heroChange': '↑ +2° vs last test',
    'heroGradient': [_indigo, _purple],
    'btnLabel': 'Start Hip Rotation Test',
    'bilateral': true,
    'leftVal': '44°',
    'rightVal': '46°',
    'symmetry': 0.96,
    'symmetryLabel': '96% ✓',
    'symmetryColor': _green,
    'history': [
      {'date': 'Mon 24 Feb', 'time': '9:38 AM', 'val': '44° / 46°', 'tag': 'PR'},
      {'date': 'Mon 17 Feb', 'time': '9:20 AM', 'val': '42° / 44°', 'tag': '+2°'},
      {'date': 'Mon 10 Feb', 'time': '9:12 AM', 'val': '40° / 42°'},
    ],
  },

  // ── ROM – Upper Body ─────────────────────────
  'Shoulder Internal Rotation': {
    'icon': Icons.sports_gymnastics,
    'iconColor': _indigo,
    'subtitle': 'Shoulder Mobility · Bilateral',
    'value': '68° / 72°',
    'unit': 'deg',
    'unitFull': 'average both sides',
    'heroLabel': 'Internal Rotation · Last Test',
    'heroChange': '— No change vs last test',
    'heroGradient': [_indigo, _purple],
    'btnLabel': 'Start Shoulder Test',
    'bilateral': true,
    'leftVal': '68°',
    'rightVal': '72°',
    'symmetry': 0.94,
    'symmetryLabel': '94% △',
    'symmetryColor': Color(0xFFFF9500),
    'history': [
      {'date': 'Mon 17 Feb', 'time': '9:45 AM', 'val': '68° / 72°'},
      {'date': 'Mon 10 Feb', 'time': '9:30 AM', 'val': '66° / 70°', 'tag': '+2°'},
      {'date': 'Mon 3 Feb',  'time': '9:20 AM', 'val': '64° / 68°'},
    ],
  },
  'Shoulder External Rotation': {
    'icon': Icons.sports_handball,
    'iconColor': _indigo,
    'subtitle': 'Shoulder Mobility · Bilateral',
    'value': '92° / 88°',
    'unit': 'deg',
    'unitFull': 'average both sides',
    'heroLabel': 'External Rotation · Last Test',
    'heroChange': '— No change vs last test',
    'heroGradient': [_indigo, _purple],
    'btnLabel': 'Start Shoulder Test',
    'bilateral': true,
    'leftVal': '92°',
    'rightVal': '88°',
    'symmetry': 0.96,
    'symmetryLabel': '96% ✓',
    'symmetryColor': _green,
    'history': [
      {'date': 'Mon 17 Feb', 'time': '9:50 AM', 'val': '92° / 88°'},
      {'date': 'Mon 10 Feb', 'time': '9:35 AM', 'val': '90° / 86°', 'tag': '+2°'},
      {'date': 'Mon 3 Feb',  'time': '9:25 AM', 'val': '88° / 84°'},
    ],
  },
};

// ─────────────────────────────────────────────
// SINGLE REUSABLE DETAIL PAGE
// ─────────────────────────────────────────────

class TestDetailPage extends StatelessWidget {
  final String title;

  const TestDetailPage({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final cfg = testConfigs[title]!;
    final bool isBilateral = cfg['bilateral'] == true;
    final List gradient = cfg['heroGradient'] as List;
    final List history = cfg['history'] as List;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF2F2F7),
        elevation: 0,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Icon(Icons.chevron_left, color: _blue, size: 32),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Hero card ──────────────────────
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [gradient[0] as Color, gradient[1] as Color],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Text(
                    (cfg['heroLabel'] as String).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    cfg['value'] as String,
                    style: const TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    cfg['unitFull'] as String,
                    style: const TextStyle(fontSize: 17, color: Colors.white70),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      cfg['heroChange'] as String,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Bilateral row (ROM only) ────────
            if (isBilateral) ...[
              _BilateralCard(
                leftVal: cfg['leftVal'] as String,
                rightVal: cfg['rightVal'] as String,
                symmetry: cfg['symmetry'] as double,
                symmetryLabel: cfg['symmetryLabel'] as String,
                symmetryColor: cfg['symmetryColor'] as Color,
              ),
              const SizedBox(height: 16),
            ],

            // ── Start button ───────────────────
            SizedBox(
              height: 56,
              child: ElevatedButton(
                onPressed: () {},
                style: ElevatedButton.styleFrom(
                  backgroundColor: gradient[0] as Color,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  cfg['btnLabel'] as String,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── History ────────────────────────
            const Text(
              'History',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.black),
            ),
            const SizedBox(height: 12),
            for (final item in history) _HistoryItem(item: item as Map<String, dynamic>),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// BILATERAL CARD WIDGET
// ─────────────────────────────────────────────

class _BilateralCard extends StatelessWidget {
  final String leftVal;
  final String rightVal;
  final double symmetry;
  final String symmetryLabel;
  final Color symmetryColor;

  const _BilateralCard({
    required this.leftVal,
    required this.rightVal,
    required this.symmetry,
    required this.symmetryLabel,
    required this.symmetryColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Left vs Right · Last Test',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _BilCol(side: 'LEFT', val: leftVal)),
              const SizedBox(width: 10),
              Expanded(child: _BilCol(side: 'RIGHT', val: rightVal)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Symmetry', style: TextStyle(fontSize: 12, color: Color(0xFF6C6C70))),
              Text(
                symmetryLabel,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: symmetryColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: symmetry,
              minHeight: 6,
              backgroundColor: const Color(0xFFE5E5EA),
              valueColor: AlwaysStoppedAnimation(symmetryColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _BilCol extends StatelessWidget {
  final String side;
  final String val;
  const _BilCol({required this.side, required this.val});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(side,
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF6C6C70),
                  letterSpacing: 0.5)),
          const SizedBox(height: 6),
          Text(val,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: Colors.black)),
          const Text('degrees',
              style: TextStyle(fontSize: 11, color: Color(0xFF6C6C70))),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// HISTORY ITEM WIDGET
// ─────────────────────────────────────────────

class _HistoryItem extends StatelessWidget {
  final Map<String, dynamic> item;
  const _HistoryItem({required this.item});

  @override
  Widget build(BuildContext context) {
    final String? tag = item['tag'] as String?;
    final bool isPR = tag == 'PR';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6, offset: const Offset(0, 1))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item['date'] as String,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(item['time'] as String,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF6C6C70))),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(item['val'] as String,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black)),
              if (tag != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isPR ? const Color(0xFFFFF0D6) : const Color(0xFFE3F9EB),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isPR ? const Color(0xFFFF9500) : const Color(0xFF34C759),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// PERFORMANCE TEST PAGE (list screen)
// ─────────────────────────────────────────────

class PerformanceTestPage extends StatelessWidget {
  const PerformanceTestPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      // Show warning dialog and pop the page after dialog is dismissed
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Feature Unavailable'),
            content: const Text('This feature is only available in the mobile app.'),
            actions: [
              TextButton(
                onPressed: (){ Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => HomePage(),
                  ),
                );},
                child: const Text('OK'),
              ),
            ],
          ),
        );
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return const Scaffold(
        body: SizedBox.shrink(),
      );
    }
    final jumpTests = ['Vertical Jump', 'Squat Jump', 'Reactive Strength'];
    final sprintTests = ['10m Sprint', '30m Sprint', '505 Agility'];
    

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      appBar: AppBar(
        title: const Text('Performance Test'),
        backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(title: 'Jump Testing'),
            for (final key in jumpTests) _TestListItem(testKey: key, accentColor: _blue),
            _SectionHeader(title: 'Sprint Testing'),
            for (final key in sprintTests) _TestListItem(testKey: key, accentColor: _green),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// SHARED LIST WIDGETS
// ─────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(title,
          style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6C6C70),
              letterSpacing: 0.5)),
    );
  }
}

class _TestListItem extends StatelessWidget {
  final String testKey;
  final Color accentColor;
  const _TestListItem({required this.testKey, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final cfg = testConfigs[testKey]!;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TestDetailPage(title: testKey)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Icon(
                  cfg['icon'] as IconData,
                  size: 24,
                  color: cfg['iconColor'] as Color? ?? accentColor,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(testKey,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(cfg['subtitle'] as String,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF6C6C70))),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('${cfg['value']} ${cfg['unit']}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black)),
                const SizedBox(height: 2),
                const Text('days ago',
                    style: TextStyle(fontSize: 11, color: Color(0xFF6C6C70))),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: Color(0xFFC7C7CC), size: 20),
          ],
        ),
      ),
    );
  }
}