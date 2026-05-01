import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'home_page.dart';
import '../widgets/kivo_logo.dart';

class ViewDataPage extends StatefulWidget {
  const ViewDataPage({super.key});

  @override
  State<ViewDataPage> createState() => _ViewDataPageState();
}

class _ViewDataPageState extends State<ViewDataPage> {
  List<bool> expanded = [true, false, false, false];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 255, 255, 255),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double baseWidth = 375.0;
            final double scale = (constraints.maxWidth / baseWidth).clamp(1.0, 1.5);
            final double containerWidth = 350 * scale;
            final double titleFontSize = (24 * scale).clamp(0, 32);
            final double groupTitleFontSize = (17 * scale).clamp(0, 24);
            final double cardPaddingH = 20 * scale;
            final double cardPaddingV = 18 * scale;
            final double cardRadius = 16 * scale;
            final double cardShadow = 16 * scale;
            final double iconSize = 28 * scale;
            final double progressSize = 90 * scale;
            final double groupSpacing = 12 * scale;
            final double listSpacing = 24 * scale;
            return Center(
              child: SizedBox(
                width: containerWidth,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 400.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: 16 * scale, bottom: 8 * scale),
                        child: KivoLogo(
                          width: 100 * scale,
                          height: 56 * scale,
                        ),
                      ),
                      Text(
                        "Data",
                        style: TextStyle(
                          fontSize: titleFontSize,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF4f4f4f),
                        ),
                      ),
                      SizedBox(height: 16 * scale),
                      Expanded(
                        child: ListView(
                          children: [
                            _buildGroupCard(
                              title: "Collapse Group 2",
                              expanded: expanded[0],
                              onTap: () {
                                setState(() {
                                  expanded[0] = !expanded[0];
                                });
                              },
                              child: Row(
                                children: [
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: Padding(
                                      padding: EdgeInsets.only(right: 8.0 * scale),
                                      child: Text(
                                        "Some quick example text to build on the card title and make up the bulk of the card's content.",
                                        style: TextStyle(fontSize: (15 * scale).clamp(0, 22)),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: progressSize,
                                    height: progressSize,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CircularProgressIndicator(
                                          value: 0.75,
                                          strokeWidth: 5 * scale,
                                          backgroundColor: Colors.grey[300],
                                          valueColor: AlwaysStoppedAnimation(Color(0xFF0093FF)),
                                        ),
                                        LayoutBuilder(
                                          builder: (context, constraints) {
                                            final percentText = "75%";
                                            final fontSize = _calculatePercentageFontSize(percentText, constraints.maxWidth, scale);
                                            return Text(
                                              percentText,
                                              style: TextStyle(
                                                fontSize: 24,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0093FF),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              scale: scale,
                              groupTitleFontSize: groupTitleFontSize,
                              cardPaddingH: cardPaddingH,
                              cardPaddingV: cardPaddingV,
                              cardRadius: cardRadius,
                              cardShadow: cardShadow,
                              iconSize: iconSize,
                            ),
                            SizedBox(height: groupSpacing),
                            _buildGroupCard(
                              title: "Collapse Group 2",
                              expanded: expanded[1],
                              onTap: () {
                                setState(() {
                                  expanded[1] = !expanded[1];
                                });
                              },
                              child: SizedBox.shrink(),
                              scale: scale,
                              groupTitleFontSize: groupTitleFontSize,
                              cardPaddingH: cardPaddingH,
                              cardPaddingV: cardPaddingV,
                              cardRadius: cardRadius,
                              cardShadow: cardShadow,
                              iconSize: iconSize,
                            ),
                            SizedBox(height: groupSpacing),
                            _buildGroupCard(
                              title: "Collapse Group 3",
                              expanded: expanded[2],
                              onTap: () {
                                setState(() {
                                  expanded[2] = !expanded[2];
                                });
                              },
                              child: SizedBox.shrink(),
                              scale: scale,
                              groupTitleFontSize: groupTitleFontSize,
                              cardPaddingH: cardPaddingH,
                              cardPaddingV: cardPaddingV,
                              cardRadius: cardRadius,
                              cardShadow: cardShadow,
                              iconSize: iconSize,
                            ),
                            SizedBox(height: groupSpacing),
                            _buildGroupCard(
                              title: "Collapse Group 4",
                              expanded: expanded[3],
                              onTap: () {
                                setState(() {
                                  expanded[3] = !expanded[3];
                                });
                              },
                              child: SizedBox.shrink(),
                              scale: scale,
                              groupTitleFontSize: groupTitleFontSize,
                              cardPaddingH: cardPaddingH,
                              cardPaddingV: cardPaddingV,
                              cardRadius: cardRadius,
                              cardShadow: cardShadow,
                              iconSize: iconSize,
                            ),
                            SizedBox(height: listSpacing),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left, color: Color(0xFF0093FF), size: 32),
              onPressed: () {
                Navigator.pop(context);
              },
            ),
            IconButton(
              icon: const Icon(Icons.home, color: Color(0xFF0093FF), size: 32),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const HomePage()),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right, color: Color(0xFF0093FF), size: 32),
              onPressed: () {},
            ),
          ],
        ),
      ),
    );
  }

  double _calculatePercentageFontSize(String text, double circleDiameter, double scale) {
    double baseFontSize = circleDiameter * 0.5;
    if (text.length > 3) {
      baseFontSize *= 0.85;
    }
    return baseFontSize.clamp(10.0, circleDiameter * 0.6);
  }

  Widget _buildGroupCard({
    required String title,
    required bool expanded,
    required VoidCallback onTap,
    required Widget child,
    required double scale,
    required double groupTitleFontSize,
    required double cardPaddingH,
    required double cardPaddingV,
    required double cardRadius,
    required double cardShadow,
    required double iconSize,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(cardRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: cardShadow,
            offset: Offset(0, 8 * scale),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(cardRadius),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: cardPaddingH, vertical: cardPaddingV),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      fit: FlexFit.loose,
                      child: Text(
                        title,
                        style: TextStyle(
                          color: Color(0xFF0093FF),
                          fontWeight: FontWeight.bold,
                          fontSize: groupTitleFontSize,
                        ),
                      ),
                    ),
                    Icon(
                      expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: const Color(0xFF0093FF),
                      size: iconSize,
                    ),
                  ],
                ),
                if (expanded) ...[
                  SizedBox(height: 16 * scale),
                  child,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Flutter Demo',
          theme: ThemeData(
            primarySwatch: Colors.blue,
          ),
          home: const ViewDataPage(),
        );
      },
    );
  }
}