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
import 'package:flutter_screenutil/flutter_screenutil.dart';


class KivoLogo extends StatelessWidget {
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool useSmallLogo;

  const KivoLogo({
    super.key,
    this.width,
    this.height,
    this.fit,
    this.useSmallLogo = true,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final String assetPath = useSmallLogo
        ? (brightness == Brightness.dark
            ? 'assets/images/kivo-stacked-small.png'
            : 'assets/images/kivo-stacked-invert-small.png')
        : (brightness == Brightness.dark
            ? 'assets/images/kivo-stacked.png'
            : 'assets/images/kivo-stacked-invert.png');
    return Image.asset(
      assetPath,
      width: width ?? 60,
      height: height ?? 60,
      fit: fit,
    );
  }
}

class KivoLogoWhite extends StatelessWidget {
  final double? width;
  final double? height;
  final BoxFit? fit;
  final bool useSmallLogo;

  const KivoLogoWhite({
    super.key,
    this.width,
    this.height,
    this.fit,
    this.useSmallLogo = true,
  });

  @override
  Widget build(BuildContext context) {
    final String assetPath = 'assets/images/kivo-stacked-small.png';
    return Image.asset(
      assetPath,
      width: width ?? 85.w.clamp(85.0, 100.0),
      height: height ?? 45.h.clamp(45.0, 56.0),
      fit: fit,
    );
  }
}
