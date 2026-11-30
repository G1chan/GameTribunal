import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'ai_moderation_engine.dart';
import 'case_service.dart';

/// 겜문철 대법정 공식 판결문 PDF 생성 및 출력/저장 서비스
class VerdictPdfService {
  VerdictPdfService._();
  static final instance = VerdictPdfService._();

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.year}.$m.$d $h:$min';
  }

  Future<void> exportOfficialVerdictPdf({
    required CaseRecord record,
    required String summaryText,
    required int? highTierLeftPercent,
    required int highTierCount,
    required List<CaseComment> topComments,
    VerdictAiSummary? aiSummary,
  }) async {
    pw.Font? regularFont;
    pw.Font? boldFont;
    try {
      regularFont = await PdfGoogleFonts.nanumGothicRegular();
      boldFont = await PdfGoogleFonts.nanumGothicBold();
    } catch (_) {
      regularFont = pw.Font.helvetica();
      boldFont = pw.Font.helveticaBold();
    }

    final theme = pw.ThemeData.withFont(
      base: regularFont,
      bold: boldFont,
    );

    final doc = pw.Document(
      title: '겜문철 공식 판결문 - ${record.title}',
      author: 'GameTribunal Court',
      theme: theme,
    );

    const primaryColor = PdfColor.fromInt(0xFF7C3AED);
    const blueColor = PdfColor.fromInt(0xFF2563EB);
    const darkBg = PdfColor.fromInt(0xFF1F1633);
    const goldColor = PdfColor.fromInt(0xFFD97706);
    const stampRed = PdfColor.fromInt(0xFFDC2626);
    const lightGray = PdfColor.fromInt(0xFFF3F4F6);
    const borderGray = PdfColor.fromInt(0xFFD1D5DB);
    const mutedText = PdfColor.fromInt(0xFF4B5563);

    final leftFlex = record.leftPercent.clamp(1, 99);
    final rightFlex = (100 - record.leftPercent).clamp(1, 99);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          // 1) 상단 공식 헤더
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              color: darkBg,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  'GAMETRIBUNAL SUPREME COURT',
                  style: const pw.TextStyle(
                    color: goldColor,
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.5,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  '겜문철 대법정 공식 판결문',
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  '사건번호: GT-${record.id.substring(0, record.id.length > 8 ? 8 : record.id.length).toUpperCase()}  |  발급일시: ${_formatDate(DateTime.now())}',
                  style: const pw.TextStyle(
                    color: PdfColors.grey300,
                    fontSize: 9.5,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // 2) 사건 기본 정보 표
          pw.Table(
            border: pw.TableBorder.all(color: borderGray, width: 0.7),
            columnWidths: const {
              0: pw.FixedColumnWidth(90),
              1: pw.FlexColumnWidth(),
              2: pw.FixedColumnWidth(90),
              3: pw.FlexColumnWidth(),
            },
            children: [
              _infoRow('사건명', record.title, '판결 상태', record.statusLabel, lightGray),
              _infoRow(
                '종목 / 티어',
                '${record.game} (${record.tier})',
                '사건 유형',
                record.type,
                lightGray,
              ),
              _infoRow(
                '제보자',
                record.authorNickname,
                '참여 배심원',
                '총 ${record.totalVotes}명',
                lightGray,
              ),
            ],
          ),
          pw.SizedBox(height: 16),

          // 3) 주문 (과실 비율 바)
          pw.Text(
            '1. 주문 및 과실 비율',
            style: const pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: lightGray,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: borderGray, width: 0.8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Party A (신청인 과실) ${record.leftPercent}% (${record.leftVotes}표)',
                      style: const pw.TextStyle(
                        color: primaryColor,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                    pw.Text(
                      'Party B (상대방 과실) ${record.rightPercent}% (${record.rightVotes}표)',
                      style: const pw.TextStyle(
                        color: blueColor,
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),
                pw.ClipRRect(
                  horizontalRadius: 4,
                  verticalRadius: 4,
                  child: pw.Row(
                    children: [
                      pw.Expanded(
                        flex: leftFlex,
                        child: pw.Container(height: 12, color: primaryColor),
                      ),
                      pw.Expanded(
                        flex: rightFlex,
                        child: pw.Container(height: 12, color: blueColor),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Text(
                  summaryText,
                  style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
                ),
                if (highTierLeftPercent != null) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '※ 상위 티어(플래티넘 이상) 배심원 $highTierCount명 집계: 신청인 $highTierLeftPercent% vs 상대방 ${100 - highTierLeftPercent}%',
                    style: const pw.TextStyle(
                      fontSize: 9.5,
                      color: mutedText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // 4) 양측 당사자 진술
          pw.Text(
            '2. 양측 당사자 주요 진술',
            style: const pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          _statementBox(
            'Party A · 신청인 주장',
            record.partyAStatement.isEmpty
                ? '등록된 진술 없음'
                : record.partyAStatement,
            primaryColor,
          ),
          pw.SizedBox(height: 8),
          _statementBox(
            'Party B · 상대방 주장',
            record.partyBStatement.isEmpty
                ? '등록된 진술 없음'
                : record.partyBStatement,
            blueColor,
          ),

          // 5) AI 3줄 판결 요약 (생성된 경우)
          if (aiSummary != null) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              '3. AI 판결 핵심 요약',
              style: const pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: primaryColor, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '• 핵심 쟁점: ${aiSummary.issueLine}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '• 신청인 요지: ${aiSummary.partyALine}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '• 상대방 요지: ${aiSummary.partyBLine}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    '• 종합 결론: ${aiSummary.verdictLine}',
                    style: const pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 6) 공감 상위 배심원 의견
          if (topComments.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              '배심원 핵심 판결 근거 (공감 상위)',
              style: const pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            ...topComments.map(
              (c) => pw.Container(
                width: double.infinity,
                margin: const pw.EdgeInsets.only(bottom: 6),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: lightGray,
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${c.authorNickname} (${c.sideLabel})  ·  공감 ${c.likeCount}',
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(c.content, style: const pw.TextStyle(fontSize: 10)),
                  ],
                ),
              ),
            ),
          ],

          pw.SizedBox(height: 24),

          // 7) 하단 서명 및 공식 직인 도장
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    '위와 같이 배심원단의 집단 지성으로 판결을 선고함.',
                    style: const pw.TextStyle(fontSize: 10.5, color: mutedText),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '겜문철 온라인 대법정 재판부',
                    style: const pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(width: 14),
              pw.Container(
                width: 54,
                height: 54,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  shape: pw.BoxShape.circle,
                  border: pw.Border.all(color: stampRed, width: 2.2),
                ),
                child: pw.Text(
                  '겜문철\n대법정\n직인',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    color: stampRed,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    lineSpacing: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final safeName = record.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    await Printing.layoutPdf(
      name: 'gametribunal_verdict_$safeName.pdf',
      onLayout: (_) async => doc.save(),
    );
  }

  pw.TableRow _infoRow(
    String k1,
    String v1,
    String k2,
    String v2,
    PdfColor labelBg,
  ) {
    return pw.TableRow(
      children: [
        pw.Container(
          color: labelBg,
          padding: const pw.EdgeInsets.all(7),
          child: pw.Text(
            k1,
            style: const pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(7),
          child: pw.Text(v1, style: const pw.TextStyle(fontSize: 9.5)),
        ),
        pw.Container(
          color: labelBg,
          padding: const pw.EdgeInsets.all(7),
          child: pw.Text(
            k2,
            style: const pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(7),
          child: pw.Text(v2, style: const pw.TextStyle(fontSize: 9.5)),
        ),
      ],
    );
  }

  pw.Widget _statementBox(String title, String body, PdfColor accent) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: accent, width: 0.9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              color: accent,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            body,
            style: const pw.TextStyle(fontSize: 10, lineSpacing: 2.5),
          ),
        ],
      ),
    );
  }
}