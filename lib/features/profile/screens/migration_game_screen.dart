import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Hidden mini-game accessed by tapping the email pill on ProfileScreen,
/// matching iOS `MigrationGameView.swift`.
class MigrationGameScreen extends StatefulWidget {
  const MigrationGameScreen({super.key});

  @override
  State<MigrationGameScreen> createState() => _MigrationGameScreenState();
}

class _MigrationGameScreenState extends State<MigrationGameScreen>
    with TickerProviderStateMixin {
  static const List<String> _birdAssets = [
    'assets/images/game/falcon_amur.png',
    'assets/images/game/tern_arctic.png',
    'assets/images/game/fairy_bluebird_asian.png',
    'assets/images/game/headed_goose_bar.png',
    'assets/images/game/weaver_baya.png',
    'assets/images/game/kite_black.png',
  ];

  final _rng = math.Random();
  final List<_BirdInstance> _birds = [];

  Timer? _countdownTimer;
  Timer? _spawnTimer;

  int _score = 0;
  int _timeRemaining = 30;
  bool _gameActive = false;
  bool _showExplanation = true;
  bool _showGameOver = false;
  Size _playAreaSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_gameActive) return;
      if (_timeRemaining > 0) {
        setState(() => _timeRemaining--);
      } else {
        setState(() {
          _gameActive = false;
          _showGameOver = true;
        });
      }
    });
    _spawnTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (!mounted || !_gameActive) return;
      _spawnBird();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _spawnTimer?.cancel();
    for (final bird in _birds) {
      bird.dispose();
    }
    super.dispose();
  }

  void _startGame() {
    _clearBirds();
    setState(() {
      _score = 0;
      _timeRemaining = 30;
      _showExplanation = false;
      _showGameOver = false;
      _gameActive = true;
    });
    for (var i = 0; i < 3; i++) {
      _spawnBird();
    }
  }

  void _clearBirds() {
    for (final bird in _birds) {
      bird.dispose();
    }
    _birds.clear();
  }

  void _spawnBird() {
    if (!mounted) return;
    final width = math.max(_playAreaSize.width, 320.0);
    final height = math.max(_playAreaSize.height, 480.0);
    final minY = 140.0;
    final maxY = math.max(minY + 40.0, height - 150.0);
    final y = minY + _rng.nextDouble() * (maxY - minY);
    final isFastBird = _rng.nextDouble() < 0.35;
    final durationMs =
        isFastBird ? 1100 + _rng.nextInt(700) : 1800 + _rng.nextInt(1700);

    final flyController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: durationMs),
    );
    final popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    final bird = _BirdInstance(
      assetPath: _birdAssets[_rng.nextInt(_birdAssets.length)],
      y: y,
      startX: -100,
      endX: width + 100,
      flyController: flyController,
      popController: popController,
    );

    flyController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _birds.remove(bird);
        });
        bird.dispose();
      }
    });

    setState(() => _birds.add(bird));
    flyController.forward();
  }

  void _tapBird(_BirdInstance bird) {
    if (!_gameActive || bird.tapped) return;
    bird.tapped = true;
    HapticFeedback.mediumImpact();
    setState(() => _score++);
    bird.popController.forward().whenComplete(() {
      if (!mounted) return;
      setState(() {
        _birds.remove(bird);
      });
      bird.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          _playAreaSize = constraints.biggest;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Sky Gradient
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF66B2E5),
                      Color(0xFF1A66B2),
                    ],
                  ),
                ),
              ),
              // Atmospheric Clouds
              ...List.generate(5, (i) {
                return Positioned(
                  left: (i * 100.0) - 80,
                  top: (i * 140.0) - 40,
                  child: IgnorePointer(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 35, sigmaY: 35),
                      child: Container(
                        width: 220,
                        height: 110,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              // Flying Birds
              ..._birds.map((bird) {
                return AnimatedBuilder(
                  key: ValueKey(bird.hashCode),
                  animation: Listenable.merge([
                    bird.flyController,
                    bird.popController,
                  ]),
                  builder: (_, _) {
                    final x = lerpDouble(
                          bird.startX,
                          bird.endX,
                          bird.flyController.value,
                        ) ??
                        bird.startX;
                    final scale = lerpDouble(0.8, 1.5, bird.popController.value) ?? 0.8;
                    final opacity = 1.0 - bird.popController.value;
                    return Positioned(
                      left: x - 40,
                      top: bird.y - 40,
                      child: GestureDetector(
                        onTap: () => _tapBird(bird),
                        child: Opacity(
                          opacity: opacity.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: scale,
                            child: Image.asset(
                              bird.assetPath,
                              width: 80,
                              height: 80,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.flutter_dash,
                                size: 64,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              }),
              // HUD
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 20,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'SCORE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '$_score',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'TIME',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '${_timeRemaining}s',
                                style: TextStyle(
                                  color: _timeRemaining < 10
                                      ? Colors.redAccent
                                      : Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.3),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 30,
                            vertical: 10,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: const Text(
                          'EXIT',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_showExplanation) _buildExplanationOverlay(),
              if (!_showExplanation && _showGameOver) _buildGameOverOverlay(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildExplanationOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.85),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.flutter_dash,
              size: 60,
              color: Colors.blue,
            ),
            const SizedBox(height: 20),
            const Text(
              'Help the Birds Migrate!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            const _BulletPoint('Tap the birds as they fly across the screen.'),
            const SizedBox(height: 10),
            const _BulletPoint('Each bird you help scores 1 point.'),
            const SizedBox(height: 10),
            const _BulletPoint(
              'You have 30 seconds to help as many as you can.',
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 210,
              height: 50,
              child: FilledButton(
                onPressed: _startGame,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: const Text(
                  'Start Migration',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGameOverOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.8),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Migration Complete! 🐦',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'You helped $_score birds reach their destination.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.82),
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 210,
              height: 50,
              child: FilledButton(
                onPressed: _startGame,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: const Text(
                  'Play Again',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Back to Profile',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BulletPoint extends StatelessWidget {
  final String text;
  const _BulletPoint(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '• ',
          style: TextStyle(
            color: Colors.blue,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }
}

class _BirdInstance {
  final String assetPath;
  final double y;
  final double startX;
  final double endX;
  final AnimationController flyController;
  final AnimationController popController;
  bool tapped = false;
  bool _disposed = false;

  _BirdInstance({
    required this.assetPath,
    required this.y,
    required this.startX,
    required this.endX,
    required this.flyController,
    required this.popController,
  });

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    flyController.dispose();
    popController.dispose();
  }
}
