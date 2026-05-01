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
import 'dart:ui';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'readiness_chart.dart';
import '../global_data.dart';

class Carousel extends StatelessWidget {
  final List<Widget> children;
  final int initialPage;
  final double viewportFraction;
  final double containerWidth;
  final double containerHeight;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;
  final BoxBorder? border;

  const Carousel({
    Key? key,
    required this.children,
    this.initialPage = 0,
    this.viewportFraction = 0.8,
    this.containerWidth = 300,
    this.containerHeight = 320,
    this.backgroundColor,
    this.borderRadius,
    this.border,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final int realLength = children.length;
    final int kMiddlePage = 10000 * (realLength == 0 ? 1 : realLength);
    final PageController controller = PageController(
      viewportFraction: viewportFraction,
      initialPage: kMiddlePage + (initialPage % (realLength == 0 ? 1 : realLength)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: PageView.builder(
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
                value = (1 - (value.abs() * 0.2)).clamp(0.8, 1.0);
              }
              return Center(
                child: Transform.scale(
                  scale: value,
                  child: Container(
                    width: containerWidth.w.clamp(200, 540),
                    height: containerHeight.h.clamp(200, 540),
                    margin: const EdgeInsets.symmetric(horizontal: 12.0),
                    decoration: BoxDecoration(
                      color: backgroundColor ?? Colors.white,
                      borderRadius: borderRadius ?? BorderRadius.circular(24),
                      border: border ?? Border.all(color: Colors.grey.withOpacity(0.3), width: 2.0),
                    ),
                    child: children.isNotEmpty ? children[loopedIndex] : const SizedBox.shrink(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class CarouselDisplay extends StatelessWidget {
  final int initialPage;
  final List<double> values;
  const CarouselDisplay({super.key, this.initialPage = 0, required this.values});

  @override
  Widget build(BuildContext context) {
    final List<String> radialLabels = [
      'Training Load',
      'Heart Rate Load',
      'Physical Load',
      'Monotony',
      'Strain',
      'ASW',
      'ACWR',
    ];
    final List<String> radialDescriptions = [
      'Subjective measurement of training; calculated by using your session RPE (Rating of Perceived Exertion) by Duration of session.',
      'Measurement taken from heart rate data which calculates a specific load based off training in higher heart rate zones.',
      'A combined measurement of total distance, high speed metres and high metabolic load. This provides an estimate of how difficult the session was using objective values.',
      'A calculation for the variety of training day to day. The more variation in training load the better the score.',
      'This combines the overall Training Load with Monotony to determine the overall strain on your body currently',
      'Labelled Acute Stress Workload; the 7 day average training load compared to the last 14 day average training load. This will identify spikes in recent training to identify potential risk of injury. This weights stronger towards more recent training.',
      'Labeled Acute to Chronic Workload Ratio; the 7 day average training load compared to the last 28 day average training load. This will identify spikes in recent training to identify potential risk of injury. This weights stronger towards more recent training.',
    ];
    final int realLength = radialLabels.length;
    final List<Widget> children = List.generate(realLength, (index) {
      return Container(
        padding: EdgeInsets.all(10.0.sp.clamp(10, 16)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width:  MediaQuery.of(context).size.width * 0.4,
              height: MediaQuery.of(context).size.height * 0.4,
              padding: const EdgeInsets.all(8.0),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SingleReadinessRadialChart(
                  index: index,
                  value: values[index],
                  showLabel: false,
                ),
              ),
            ),
            Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    radialLabels[index],
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.sp.clamp(14, 24),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 8.h.clamp(8, 12)),
            Expanded(
              child: Center(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(39, 71, 71, 71),
                    borderRadius: BorderRadius.circular(14.0),
                    border: Border.all(
                      color: const Color.fromARGB(
                        255,
                        210,
                        210,
                        210,
                      ),
                      width: 2.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                        ),
                        child: Text(
                          radialDescriptions[index],
                          style: TextStyle(
                            color: Color.fromARGB(
                              255,
                              255,
                              255,
                              255,
                            ),
                            fontSize: 12.sp.clamp(12, 26),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });

    return Carousel(
      initialPage: initialPage,
      viewportFraction: 0.8,
      containerWidth: 300,
      backgroundColor: AppColors.primary2.withOpacity(0.9),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: const Color.fromARGB(
          154,
          255,
          255,
          255,
        ).withOpacity(0.7),
        width: 3.0,
      ),
      children: children,
    );
  }
}
