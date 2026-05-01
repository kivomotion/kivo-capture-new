import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../global_data.dart';
import 'testing_pages/performance_test_page.dart';
import 'testing_pages/rangeofmotion_test_page.dart';
import '../widgets/custom_nav_bar.dart';
import 'home_page.dart';
class TestingPage extends StatelessWidget {
  const TestingPage({super.key});

  @override
  Widget build(BuildContext context) {
    
    final List<Map<String, dynamic>> topTestScore = [
      {
        'icon': Icons.arrow_upward_rounded,
        'iconColor': Colors.green,
        'title': 'Vertical Jump',
        'subtitle': 'Jump Test',
        'value': '28.5',
        'unit': 'cm',
      },
      {
        'icon': Icons.fitness_center,
        'iconColor': Colors.blue,
        'title': 'Squat Jump',
        'subtitle': 'Jump Test',
        'value': '26.2',
        'unit': 'cm',
      },
      {
        'icon': Icons.loop_rounded,
        'iconColor': Colors.orange,
        'title': 'Reactive Strength',
        'subtitle': 'Jump Test',
        'value': '2.15',
        'unit': 'RSI',
      },
    ];

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.card,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Stack(
          children: [
            Padding(
              padding: kIsWeb ? EdgeInsets.symmetric(horizontal: MediaQuery.of(context).size.width * 0.3) : EdgeInsets.all(0.0),
              child: Column(
                children: [
                  // Center(child: KivoLogo(width: 100, height: 56)),
                  const SizedBox(height: 8),
                  Text(
                    'Testing',
                    style: TextStyle(
                      fontSize: 22.sp.clamp(22, 28),
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  SmallCenteredPanel(
                    border: Border.all(
                      color: const Color.fromARGB(0, 189, 189, 189),
                      width: 0,
                    ),
                    padding: const EdgeInsets.all(12),
                    // height: MediaQuery.of(context).size.height * 0.2,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        wirePanel(
                          border: Border.all(color: Colors.transparent, width: 0),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) => const PerformanceTestPage(),
                                ),
                              );
                            },
                            child: Container(
                              height: MediaQuery.of(context).size.height * 0.1,
                              padding: EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color.fromARGB(255, 29, 131, 227), Color.fromARGB(255, 51, 143, 223) , Color.fromARGB(255, 86, 161, 226)], // Ombre purple
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  wirePanel(
                                    padding: EdgeInsets.all(0),
                                    color: AppColors.card.withOpacity(0.3),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.transparent, width: 0),  
                                    child: Image.asset(
                                      'assets/images/sprint.png',
                                      width: 58,
                                      height: 58,
                                    ),
                                  ),
                                  SizedBox(width: 16),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Performance',
                                        style: TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        'Jump and Sprint Testing',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.normal,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Spacer(),
                                  Icon(Icons.chevron_right_outlined, color: Colors.white, size: 24),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 12),
                        wirePanel(
                          border: Border.all(color: Colors.transparent, width: 0),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) => const RangeOfMotionTestPage(),
                                ),
                              );
                            },
                            child: Container(
                              height: MediaQuery.of(context).size.height * 0.1,
                              padding: EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color.fromARGB(255, 93, 1, 197), Color.fromARGB(255, 165, 76, 221)], // Ombre purple
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  wirePanel(
                                    padding: EdgeInsets.all(8),
                                    color: AppColors.card.withOpacity(0.3),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.transparent, width: 0),  
                                    child: Icon(Icons.sports_gymnastics_outlined, color: Colors.white, size: 40)
                                  ),
                                  SizedBox(width: 16),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Range of Motion',
                                        style: TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Text(
                                        'Mobility and Flexibility Tests',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.normal,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Spacer(),
                                  Icon(Icons.chevron_right_outlined, color: Colors.white, size: 24),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  wirePanel(
                    margin: EdgeInsets.symmetric(horizontal: 8),
                    padding: EdgeInsets.all(8),
                    border: Border.all(color: Colors.transparent, width: 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Top Scores',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color:  Colors.black,
                          ),
                        ),
                      ]
                    )
                  ),
                  for (final test in topTestScore)
                    SmallCenteredPanel(
                      height: MediaQuery.of(context).size.height * 0.08,
                      margin: const EdgeInsets.symmetric(vertical: 6 ,horizontal: 8),
                      // boxShadow: const BoxShadow(
                      //   color: Colors.transparent,
                      //   spreadRadius: 0,
                      //   blurRadius: 0,
                      //   offset: Offset(0, 0),
                      // ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                            wirePanel(
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              color: AppColors.green.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.transparent, width: 0),
                              child: Center(
                                child: Icon(
                                  test['icon'] as IconData,
                                  size: 28,
                                  color: test['iconColor'] as Color,
                                ),
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(test['title'], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                                Text(test['subtitle'], style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                            const Spacer(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${test['value']} ${test['unit']}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black,
                                  ),
                                  ),
                                  Text('days ago', style: const TextStyle(fontSize: 14, color: Colors.grey)),
                                ],
                              ),
                            ],
                          ),
                        ),
                ],
              ),
            ),
            // Nav bar: left on web, bottom on mobile
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color.fromARGB(0, 255, 255, 255).withOpacity(0),
                ),
                child: CustomNavBar(selectedIndex: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
