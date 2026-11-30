import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../models/avatar_config.dart';

/// AvatarConfig를 flutter_svg로 선명하게 렌더링하는 공통 위젯
class CustomAvatarView extends StatelessWidget {
  const CustomAvatarView({
    super.key,
    required this.config,
    this.size = 64,
    this.fullBody = false,
    this.includeBackground = true,
  });

  final AvatarConfig config;
  final double size;
  final bool fullBody;
  final bool includeBackground;

  @override
  Widget build(BuildContext context) {
    final svg = AvatarSvgBuilder.build(
      config,
      fullBody: fullBody,
      includeBackground: includeBackground,
    );
    return SvgPicture.string(
      svg,
      width: size,
      height: fullBody ? size * (140 / 120) : size,
      fit: BoxFit.contain,
    );
  }
}