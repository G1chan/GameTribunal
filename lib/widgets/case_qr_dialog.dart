import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 발표 시연이나 친구 공유 시 스마트폰으로 즉시 스캔해 접속하는 사건 QR 코드 모달
Future<void> showCaseQrDialog(
  BuildContext context, {
  required String caseId,
  required String title,
  required String game,
}) async {
  final baseOrigin = kIsWeb && Uri.base.scheme.startsWith('http')
      ? Uri.base.origin
      : 'https://gametribunal.web.app';
  final shareUrl = '$baseOrigin/?caseId=$caseId';

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Row(
        children: [
          Icon(Icons.qr_code_2_rounded, color: AppColors.primary),
          SizedBox(width: 8),
          Text(
            '사건 배심원 초대 QR',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '[$game] $title',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: QrImageView(
              data: shareUrl,
              version: QrVersions.auto,
              size: 200,
              backgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '스마트폰 카메라로 스캔하면 겜문철 웹 앱으로 바로 접속해 투표에 참여할 수 있습니다.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: dialogCtx.mutedColor,
              fontSize: 11.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            shareUrl,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx),
          child: const Text('닫기'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: shareUrl));
            if (!dialogCtx.mounted) return;
            Navigator.pop(dialogCtx);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('사건 링크를 클립보드에 복사했습니다.')),
            );
          },
          style: FilledButton.styleFrom(backgroundColor: AppColors.red),
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('링크 복사'),
        ),
      ],
    ),
  );
}