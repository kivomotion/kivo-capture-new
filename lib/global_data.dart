// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Global app colors
class AppColors {
  static final Color pageBackground = Color.fromARGB(255, 255, 255, 255);
  // static final Color pageBackground = Color(0xff4f4f4f).withOpacity(0.7);

  //main colors
  static const Color primary = Color.fromARGB(255, 54, 147, 247);
   static const Color primary2 =Color(0xff2f80ed);
  static const Color secondary = Color(0xff2c2c2c);

  static const Color wblue = Color.fromARGB(255, 2, 88, 142);

  //status colors
  static const Color info = Color(0xff2f80ed);
  static const Color sucess = Color(0xff27ae60);
  static const Color warning = Color(0xffe2b93b);
  static const Color error = Color(0xffeb5757);

  //grey colors
  static const Color black1 = Color.fromARGB(255, 0, 0, 0);
  static const Color black2 = Color(0xff282828);
  static const Color black3 = Color(0xff1d1d1d);
  static const Color gray1 = Color(0xff4f4f4f);
  static const Color gray2 = Color(0xff828282);
  static const Color gray3 = Color.fromARGB(255, 233, 233, 233);
  static const Color white = Color.fromARGB(255, 255, 255, 255);

  static const Color card = Color.fromARGB(255, 238, 238, 238);
  static const Color oatmilk  = Color.fromARGB(255, 213, 210, 202);
  static const Color oat  = Color.fromARGB(255, 241, 225, 202);


  static Color cyan800 = Colors.cyan[800]!;
  static const Color cyan = Color.fromARGB(255, 0, 225, 255);

  static const Color purple = Color(0xFFA78BFA);
  static const Color pink = Color(0xFFF472B6);
  static const Color green = Color(0xFF34D399);
  static const Color orange = Color(0xFFFB923C);
  static const Color blue = Color(0xFF60A5FA);
  static const Color yellow = Color(0xFFFBBF24);
  static const Color red = Color(0xFFEF4444);
  static const Color background = Color(0xFF060B16);
  static const Color border = Color(0xFF1A2540);
  static const Color text = Color(0xFFE2E8F0);
  static const Color muted = Color.fromARGB(255, 70, 89, 118);
  static const Color black = Color.fromARGB(255, 0, 0, 0);


  //panel colors
  static final Color panel =Color.fromARGB(155, 171, 171, 171).withOpacity(0.8);
   static const Color transparent = Color.fromARGB(0, 255, 255, 255);

}

/// Global app sizes
class AppSizes {
  static const double smallBorderRadius = 8.0;
  static const double mediumBorderRadius = 12.0;

  static const double widgetSmall = 150;
  static const double widgetMedium = 300;

  static const double padding = 16.0;
  static const double buttonHeight = 48.0;
  // Add more sizes as needed
  static const double minContainerHeight = 500;
}

/// A reusable small centered panel container for consistent sizing and style
class SmallCenteredPanel extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final BoxBorder? border;
  final BoxShadow? boxShadow;
  final EdgeInsetsGeometry? margin;

  const SmallCenteredPanel({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.color,
    this.borderRadius,
    this.border,
    this.boxShadow,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: width,
        height: height,
        padding: padding ?? const EdgeInsets.all(12.0),
        margin: margin ?? const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color ?? AppColors.white,
          borderRadius: borderRadius ?? BorderRadius.circular(AppSizes.mediumBorderRadius),
          border: border,
          boxShadow: [ boxShadow ?? 
            BoxShadow(
              color: AppColors.black1,
              offset: const Offset(3, 3),
              blurRadius: 3,
              spreadRadius: 1,
            ),
            BoxShadow(
              color: AppColors.gray1,
              offset: const Offset(-2, -2),
              blurRadius: 3,
              spreadRadius: 2,
            ),
          ],
        ),
        child: child,
      ),
    );
  }
}


/// A reusable spacer panel container for consistent sizing and style
class wirePanel extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final BorderRadiusGeometry? borderRadius;
  final BoxBorder? border;
  
  const wirePanel({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.color,
    this.borderRadius,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: width,
        height: height,
        padding: padding ?? const EdgeInsets.all(0.0),
        margin: margin ?? const EdgeInsets.all(0.0),
        decoration: BoxDecoration(
          color: color ?? AppColors.transparent,
          borderRadius: borderRadius ?? BorderRadius.circular(4),
          border: border ?? Border.all(color: Colors.black, width: 1),
        ),
        child: child
      ),
    );
  }
}

class Carousel extends StatefulWidget {
  final List<Widget> children;
  final int initialPage;
  final double viewportFraction;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;
  final BoxBorder? border;

  const Carousel({
    super.key,
    required this.children,
    this.initialPage = 0,
    this.viewportFraction =  0.35,
    this.backgroundColor,
    this.borderRadius,
    this.border,
  });

  @override
  State<Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<Carousel> {
  late final PageController controller;

  @override
  void initState() {
    super.initState();
    final realLength = widget.children.length;
    final kMiddlePage = 10000 * (realLength == 0 ? 1 : realLength);
    controller = PageController(
      viewportFraction: widget.viewportFraction,
      initialPage: kMiddlePage + (widget.initialPage % (realLength == 0 ? 1 : realLength)),
    );
    // Force rebuild after first frame to get correct scale
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int realLength = widget.children.length;
    return Padding(
      padding: const EdgeInsets.all(0),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Wrap PageView with ScrollConfiguration to enable mouse drag on web
          kIsWeb
              ? ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                    },
                    scrollbars: false,
                  ),
                  child: Listener(
                    onPointerSignal: (event) {
                      // Handle mouse wheel scrolling on web
                      if (event is PointerScrollEvent) {
                        final offset = event.scrollDelta.dy;
                        if (offset > 0) {
                          controller.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.ease,
                          );
                        } else if (offset < 0) {
                          controller.previousPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.ease,
                          );
                        }
                      }
                    },
                    child: PageView.builder(
                      controller: controller,
                      itemCount: 20000 * (realLength == 0 ? 1 : realLength),
                      physics: const BouncingScrollPhysics(),
                      scrollDirection: Axis.horizontal,
                      itemBuilder: (context, index) {
                        final int loopedIndex = realLength == 0 ? 0 : index % realLength;
                        return AnimatedBuilder(
                          animation: controller,
                          builder: (context, child) {
                            double value = 1.0;
                            if (controller.position.haveDimensions) {
                              value = ((controller.page ?? controller.initialPage).toDouble() - index).toDouble();
                              value = (1 - (value.abs() * 0.4));
                            }
                            return Center(
                              child: Transform.scale(
                                scale: value,
                                child: Container(
                                  height: MediaQuery.of(context).size.height * 0.33,
                                  decoration: BoxDecoration(
                                    color: widget.backgroundColor ?? Colors.transparent,
                                    borderRadius: widget.borderRadius ?? BorderRadius.circular(24),
                                    border: widget.border ?? Border.all(color: Colors.transparent, width: 0),
                                  ),
                                  child: widget.children.isNotEmpty ? widget.children[loopedIndex] : const SizedBox.shrink(),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                )
              : PageView.builder(
                  controller: controller,
                  itemCount: 20000 * (realLength == 0 ? 1 : realLength),
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (context, index) {
                    final int loopedIndex = realLength == 0 ? 0 : index % realLength;
                    return AnimatedBuilder(
                      animation: controller,
                      builder: (context, child) {
                        double value = 1.0;
                        if (controller.position.haveDimensions) {
                          value = ((controller.page ?? controller.initialPage).toDouble() - index).toDouble();
                          value = (1 - (value.abs() * 0.4));
                        }
                        return Center(
                          child: Transform.scale(
                            scale: value,
                            child: Container(
                              height: MediaQuery.of(context).size.height * 0.35,
                              decoration: BoxDecoration(
                                color: widget.backgroundColor ?? Colors.transparent,
                                borderRadius: widget.borderRadius ?? BorderRadius.circular(24),
                                border: widget.border ?? Border.all(color: Colors.transparent, width: 0),
                              ),
                              child: widget.children.isNotEmpty ? widget.children[loopedIndex] : const SizedBox.shrink(),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
          if(!kIsWeb) ...[
          // Left button
          Positioned(
            left: 0,
            child: IconButton(
              icon: Icon(Icons.chevron_left, size: 24, color: Colors.black),
              style: IconButton.styleFrom(
                padding: const EdgeInsets.all(0),
                shape: CircleBorder(),
              ),
              onPressed: () {
                controller.previousPage(duration: Duration(milliseconds: 300), curve: Curves.ease);
              },
            ),
          ),
          // Right button
          Positioned(
            right: 0,
            child: IconButton(
              icon: Icon(Icons.chevron_right, size: 24, color: Colors.black),
              style: IconButton.styleFrom(
                padding: const EdgeInsets.all(0),
                shape: CircleBorder(),
              ),
              onPressed: () {
                controller.nextPage(duration: Duration(milliseconds: 300), curve: Curves.ease);
              },
            ),
          ),
          ]
        ],
      ),
    );
  }
}

/// Converts a value to the units saved in shared preferences for distance, time, or distance over time (e.g., speed)
/// Pass only distance, only time, or both for distance/time conversion.
Future<String> convertToSavedMetric({num? distance, num? time}) async {
  final prefs = await SharedPreferences.getInstance();
  final distanceUnit = prefs.getString('distanceUnit') ?? 'M';
  final timeUnit = prefs.getString('timeUnit') ?? 'S';

  String? distanceStr;
  String? timeStr;
  double? convertedDistance;
  double? convertedTime;

  if (distance != null) {
    convertedDistance = distance.toDouble();
    switch (distanceUnit) {
      case 'M':
        distanceStr = 'm';
        break;
      case 'Km':
        convertedDistance = distance / 1000;
        distanceStr = 'km';
        break;
      case 'Mi':
        convertedDistance = distance / 1609.34;
        distanceStr = 'mi';
        break;
      case 'Yd':
        convertedDistance = distance / 0.9144;
        distanceStr = 'yd';
        break;
      case 'Ft':
        convertedDistance = distance / 0.3048;
        distanceStr = 'ft';
        break;
      case 'In':
        convertedDistance = distance / 0.0254;
        distanceStr = 'in';
        break;
      default:
        distanceStr = distanceUnit;
    }
  }

  if (time != null) {
    convertedTime = time.toDouble();
    switch (timeUnit) {
      case 'S':
        timeStr = 's';
        break;
      case 'Min':
        convertedTime = time / 60;
        timeStr = 'min';
        break;
      case 'Hr':
        convertedTime = time / 3600;
        timeStr = 'hr';
        break;
      default:
        timeStr = timeUnit;
    }
  }

  // Only distance
  if (distance != null && time == null) {
    String formatted = convertedDistance!.toStringAsFixed(4).replaceFirst(RegExp(r'([.]*0+)(?!.*\d)'), '');
    return '$formatted $distanceStr';
  }
  // Only time
  if (time != null && distance == null) {
    String formatted = convertedTime!.toStringAsFixed(4).replaceFirst(RegExp(r'([.]*0+)(?!.*\d)'), '');
    return '$formatted $timeStr';
  }
  // Both distance and time (distance/time)
  if (distance != null && time != null) {
    double value = (convertedDistance! / convertedTime!);
    String formatted = value.toStringAsFixed(4).replaceFirst(RegExp(r'([.]*0+)(?!.*\d)'), '');
    return '$formatted $distanceStr/$timeStr';
  }
  // If neither provided
  return '';
}