import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../global_data.dart';

// ─────────────────────────────────────────────
// COLORS
// ─────────────────────────────────────────────

const _purple = Color(0xFFAF52DE);
const _indigo = Color(0xFF5E5CE6);
const _green  = Color(0xFF34C759);
const _orange = Color(0xFFFF9500);

// ─────────────────────────────────────────────
// ROM TEST CONFIG MAP
// ─────────────────────────────────────────────

final Map<String, Map<String, dynamic>> romTestConfigs = {

  // ── Lower Body ───────────────────────────────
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
    'symmetryColor': _orange,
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

  // ── Upper Body ───────────────────────────────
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
    'symmetryColor': _orange,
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
// RANGE OF MOTION LIST PAGE
// ─────────────────────────────────────────────

class RangeOfMotionTestPage extends StatelessWidget {
  const RangeOfMotionTestPage({super.key});

  @override
  Widget build(BuildContext context) {
    const lowerBodyTests = [
      'Straight Leg Raise',
      'Hip Internal Rotation',
      'Hip External Rotation',
    ];
    const upperBodyTests = [
      'Shoulder Internal Rotation',
      'Shoulder External Rotation',
    ];

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      appBar: AppBar(
        title: const Text('Range of Motion'),
        backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RomSectionHeader(title: 'Lower Body'),
            for (final key in lowerBodyTests)
              _RomListItem(testKey: key, accentColor: _purple),
            _RomSectionHeader(title: 'Upper Body'),
            for (final key in upperBodyTests)
              _RomListItem(testKey: key, accentColor: _orange),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// ROM DETAIL PAGE
// ─────────────────────────────────────────────

class RomDetailPage extends StatelessWidget {
  final String title;
  const RomDetailPage({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final cfg = romTestConfigs[title]!;
    final List gradient = cfg['heroGradient'] as List;
    final List history  = cfg['history'] as List;

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF2F2F7),
        elevation: 0,
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Icon(Icons.chevron_left, color: _indigo, size: 32),
        ),
        title: Text(
          title,
          style: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w700, color: Colors.black),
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
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 5),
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

            // ── Bilateral card ─────────────────
            _BilateralCard(
              leftVal:       cfg['leftVal']       as String,
              rightVal:      cfg['rightVal']      as String,
              symmetry:      cfg['symmetry']      as double,
              symmetryLabel: cfg['symmetryLabel'] as String,
              symmetryColor: cfg['symmetryColor'] as Color,
            ),
            const SizedBox(height: 16),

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
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(
                  cfg['btnLabel'] as String,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── History ────────────────────────
            const Text(
              'History',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.black),
            ),
            const SizedBox(height: 12),
            for (final item in history)
              _HistoryItem(item: item as Map<String, dynamic>),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// BILATERAL CARD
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
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Left vs Right · Last Test',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.black),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _BilCol(side: 'LEFT',  val: leftVal)),
              const SizedBox(width: 10),
              Expanded(child: _BilCol(side: 'RIGHT', val: rightVal)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Symmetry',
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF6C6C70))),
              Text(symmetryLabel,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: symmetryColor)),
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
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.black)),
          const Text('degrees',
              style: TextStyle(fontSize: 11, color: Color(0xFF6C6C70))),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// HISTORY ITEM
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
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 1))
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item['date'] as String,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(item['time'] as String,
                  style: const TextStyle(
                      fontSize: 12, color: Color(0xFF6C6C70))),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(item['val'] as String,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.black)),
              if (tag != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: isPR
                        ? const Color(0xFFFFF0D6)
                        : const Color(0xFFE3F9EB),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isPR
                          ? const Color(0xFFFF9500)
                          : const Color(0xFF34C759),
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
// SHARED LIST WIDGETS
// ─────────────────────────────────────────────

class _RomSectionHeader extends StatelessWidget {
  final String title;
  const _RomSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6C6C70),
            letterSpacing: 0.5),
      ),
    );
  }
}

class _RomListItem extends StatelessWidget {
  final String testKey;
  final Color accentColor;
  const _RomListItem({required this.testKey, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final cfg = romTestConfigs[testKey]!;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => RomDetailPage(title: testKey)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2))
          ],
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
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(cfg['subtitle'] as String,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF6C6C70))),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(cfg['value'] as String,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black)),
                const SizedBox(height: 2),
                const Text('days ago',
                    style:
                        TextStyle(fontSize: 11, color: Color(0xFF6C6C70))),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right,
                color: Color(0xFFC7C7CC), size: 20),
          ],
        ),
      ),
    );
  }
}