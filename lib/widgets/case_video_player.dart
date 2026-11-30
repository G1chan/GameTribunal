import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// 외부 화면에서 영상 현재 시간 조회 및 특정 시점 점프(seekTo)를 제어하는 컨트롤러
class CaseVideoPlayerController {
  Duration Function()? _positionGetter;
  Future<void> Function(Duration target, {bool autoPlay})? _seeker;

  Duration get currentPosition => _positionGetter?.call() ?? Duration.zero;

  Future<void> seekTo(Duration target, {bool autoPlay = true}) async {
    await _seeker?.call(target, autoPlay: autoPlay);
  }

  void _attach({
    required Duration Function() positionGetter,
    required Future<void> Function(Duration target, {bool autoPlay}) seeker,
  }) {
    _positionGetter = positionGetter;
    _seeker = seeker;
  }

  void _detach() {
    _positionGetter = null;
    _seeker = null;
  }
}

class CaseVideoPlayer extends StatefulWidget {
  const CaseVideoPlayer({
    super.key,
    required this.videoUrl,
    this.controller,
  });

  final String videoUrl;
  final CaseVideoPlayerController? controller;

  @override
  State<CaseVideoPlayer> createState() => _CaseVideoPlayerState();
}

class _CaseVideoPlayerState extends State<CaseVideoPlayer> {
  static const _speeds = [0.25, 0.5, 0.75, 1.0, 1.5];
  static const _zoomPresets = [1.0, 1.5, 2.0, 3.0];

  final _transformController = TransformationController();

  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  double _currentSpeed = 1.0;
  double _zoomScale = 1.0;
  bool _isLooping = false;
  bool _isLoading = true;
  String? _error;

  // VAR A-B 구간 반복 상태
  Duration? _loopStart;
  Duration? _loopEnd;
  bool _abLoopEnabled = false;
  bool _isJumpingAb = false;

  @override
  void initState() {
    super.initState();
    _attachExternalController();
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant CaseVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      _attachExternalController();
    }
    if (oldWidget.videoUrl != widget.videoUrl) {
      _disposeControllers();
      _initPlayer();
    }
  }

  void _attachExternalController() {
    widget.controller?._attach(
      positionGetter: () {
        final value = _videoController?.value;
        if (value == null || !value.isInitialized) return Duration.zero;
        return value.position;
      },
      seeker: (Duration target, {bool autoPlay = true}) async {
        final vc = _videoController;
        if (vc == null || !vc.value.isInitialized) return;
        final clamped = target < Duration.zero
            ? Duration.zero
            : (target > vc.value.duration ? vc.value.duration : target);
        await vc.seekTo(clamped);
        if (autoPlay && !vc.value.isPlaying) {
          await vc.play();
        }
      },
    );
  }

  void _onVideoTick() {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized) return;
    if (_abLoopEnabled &&
        _loopStart != null &&
        _loopEnd != null &&
        !_isJumpingAb) {
      if (vc.value.position >= _loopEnd!) {
        _isJumpingAb = true;
        vc.seekTo(_loopStart!).whenComplete(() {
          _isJumpingAb = false;
        });
      }
    }
  }

  void _disposeControllers() {
    _videoController?.removeListener(_onVideoTick);
    _chewieController?.dispose();
    _videoController?.dispose();
    _chewieController = null;
    _videoController = null;
  }

  Future<void> _initPlayer() async {
    _transformController.value = Matrix4.identity();
    setState(() {
      _isLoading = true;
      _error = null;
      _currentSpeed = 1.0;
      _zoomScale = 1.0;
      _isLooping = false;
      _loopStart = null;
      _loopEnd = null;
      _abLoopEnabled = false;
    });

    try {
      final videoController = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoUrl),
      );
      await videoController.initialize();

      if (!mounted) {
        await videoController.dispose();
        return;
      }

      videoController.addListener(_onVideoTick);

      final chewieController = ChewieController(
        videoPlayerController: videoController,
        autoPlay: false,
        looping: false,
        showOptions: false,
        customControls: const MaterialControls(),
        materialProgressColors: ChewieProgressColors(
          playedColor: AppColors.red,
          handleColor: AppColors.red,
          bufferedColor: Colors.white38,
          backgroundColor: Colors.white24,
        ),
      );

      setState(() {
        _videoController = videoController;
        _chewieController = chewieController;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '영상을 불러오지 못했습니다. ($e)';
      });
    }
  }

  String _fmt(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = total ~/ 60;
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _setSpeed(double speed) async {
    final controller = _videoController;
    if (controller == null) return;
    await controller.setPlaybackSpeed(speed);
    if (mounted) setState(() => _currentSpeed = speed);
  }

  Future<void> _seekBy(Duration offset) async {
    final controller = _videoController;
    if (controller == null) return;
    final value = controller.value;
    if (!value.isInitialized) return;

    final target = value.position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > value.duration ? value.duration : target);
    await controller.seekTo(clamped);
  }

  Future<void> _toggleLoop() async {
    final controller = _videoController;
    if (controller == null) return;
    final next = !_isLooping;
    await controller.setLooping(next);
    if (mounted) setState(() => _isLooping = next);
  }

  void _setLoopPointA() {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized) return;
    final pos = vc.value.position;
    setState(() {
      _loopStart = pos;
      if (_loopEnd != null && _loopEnd! <= pos) {
        _loopEnd = null;
        _abLoopEnabled = false;
      }
    });
  }

  Future<void> _setLoopPointB() async {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized) return;
    final pos = vc.value.position;
    final start = _loopStart ?? Duration.zero;

    if (pos <= start + const Duration(milliseconds: 400)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 2),
          content: Text('B 지점은 A 지점보다 최소 0.5초 이상 뒤에 설정해 주세요.'),
        ),
      );
      return;
    }

    setState(() {
      _loopStart = start;
      _loopEnd = pos;
      _abLoopEnabled = true;
    });
    await vc.seekTo(start);
    if (!vc.value.isPlaying) {
      await vc.play();
    }
  }

  void _clearAbLoop() {
    setState(() {
      _loopStart = null;
      _loopEnd = null;
      _abLoopEnabled = false;
    });
  }

  void _setZoom(double scale) {
    final clamped = scale.clamp(1.0, 3.5);
    _transformController.value = clamped <= 1.01
        ? Matrix4.identity()
        : Matrix4.diagonal3Values(clamped, clamped, 1.0);
    setState(() => _zoomScale = clamped);
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _transformController.dispose();
    _disposeControllers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        height: 210,
        decoration: BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.red),
              SizedBox(height: 10),
              Text(
                '증거 영상 불러오는 중...',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null ||
        _chewieController == null ||
        _videoController == null) {
      return Container(
        height: 210,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white70, size: 32),
              const SizedBox(height: 8),
              Text(
                _error ?? '영상을 재생할 수 없습니다.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _initPlayer,
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('다시 시도'),
              ),
            ],
          ),
        ),
      );
    }

    final ratio = _videoController!.value.aspectRatio;
    final safeRatio = (ratio.isFinite && ratio > 0) ? ratio : 16 / 9;
    final isZoomed = _zoomScale > 1.02;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            color: Colors.black,
            child: AspectRatio(
              aspectRatio: safeRatio,
              child: Stack(
                children: [
                  InteractiveViewer(
                    transformationController: _transformController,
                    minScale: 1.0,
                    maxScale: 3.5,
                    panEnabled: isZoomed,
                    onInteractionEnd: (_) {
                      final next =
                          _transformController.value.getMaxScaleOnAxis();
                      if ((next - _zoomScale).abs() > 0.02) {
                        setState(() => _zoomScale = next.clamp(1.0, 3.5));
                      }
                    },
                    child: Material(
                      color: Colors.black,
                      child: Chewie(controller: _chewieController!),
                    ),
                  ),
                  if (_abLoopEnabled &&
                      _loopStart != null &&
                      _loopEnd != null)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.red),
                        ),
                        child: Text(
                          'VAR A-B 반복 ${_fmt(_loopStart!)} ~ ${_fmt(_loopEnd!)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  if (isZoomed)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        onTap: () => _setZoom(1.0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(
                            '${_zoomScale.toStringAsFixed(1)}x · 초기화',
                            style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // 1) 미세 탐색 & 전체 반복
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _seekBy(const Duration(seconds: -3)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.replay_5_rounded, size: 17),
                label: const Text(
                  '-3초',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _seekBy(const Duration(seconds: 3)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.forward_5_rounded, size: 17),
                label: const Text(
                  '+3초',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _toggleLoop,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  backgroundColor: _isLooping ? context.redPaleColor : null,
                  foregroundColor: _isLooping ? AppColors.red : null,
                  side: BorderSide(
                    color: _isLooping ? AppColors.red : context.lineColor,
                  ),
                ),
                icon: const Icon(Icons.repeat_rounded, size: 17),
                label: Text(
                  _isLooping ? '반복 ON' : '반복 OFF',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 2) VAR A-B 구간 반복 컨트롤 바
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: context.surfaceColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _abLoopEnabled ? AppColors.red : context.lineColor,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.repeat_one_rounded,
                size: 16,
                color: AppColors.red,
              ),
              const SizedBox(width: 5),
              const Text(
                'A-B 구간',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: _loopStart != null
                          ? context.redPaleColor
                          : null,
                      label: Text(
                        _loopStart != null
                            ? 'A ${_fmt(_loopStart!)}'
                            : 'A 시작 설정',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _loopStart != null
                              ? AppColors.red
                              : context.inkColor,
                        ),
                      ),
                      onPressed: _setLoopPointA,
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: _abLoopEnabled
                          ? context.redPaleColor
                          : null,
                      label: Text(
                        _loopEnd != null ? 'B ${_fmt(_loopEnd!)}' : 'B 끝 설정',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _abLoopEnabled
                              ? AppColors.red
                              : context.inkColor,
                        ),
                      ),
                      onPressed: _setLoopPointB,
                    ),
                    if (_loopStart != null || _loopEnd != null)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text(
                          '해제',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: _clearAbLoop,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 3) VAR 화면 확대 배율
        Row(
          children: [
            Icon(
              Icons.zoom_in_rounded,
              size: 16,
              color: context.mutedColor,
            ),
            const SizedBox(width: 5),
            Text(
              'VAR 확대',
              style: TextStyle(
                color: context.mutedColor,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _zoomPresets.map((z) {
                    final active = (_zoomScale - z).abs() < 0.15;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${z}x'),
                        selected: active,
                        visualDensity: VisualDensity.compact,
                        selectedColor: context.redPaleColor,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: active ? AppColors.red : context.mutedColor,
                        ),
                        onSelected: (_) => _setZoom(z),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // 4) 판독 배속
        Row(
          children: [
            Icon(
              Icons.slow_motion_video_rounded,
              size: 16,
              color: context.mutedColor,
            ),
            const SizedBox(width: 5),
            Text(
              '판독 배속',
              style: TextStyle(
                color: context.mutedColor,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _speeds.map((s) {
                    final active = _currentSpeed == s;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${s}x'),
                        selected: active,
                        visualDensity: VisualDensity.compact,
                        selectedColor: context.redPaleColor,
                        labelStyle: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: active ? AppColors.red : context.mutedColor,
                        ),
                        onSelected: (_) => _setSpeed(s),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}