import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/app_typography.dart';
import '../../core/brand_logo.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/restaurant_provider.dart';
import '../../services/speech_service.dart';
import '../../services/supabase_service.dart';

class StaffLoginWindow extends ConsumerStatefulWidget {
  final void Function(StaffMember staff)? onLoginSuccess;

  const StaffLoginWindow({super.key, this.onLoginSuccess});

  @override
  ConsumerState<StaffLoginWindow> createState() => _StaffLoginWindowState();
}

class _StaffLoginWindowState extends ConsumerState<StaffLoginWindow> with SingleTickerProviderStateMixin {
  String _enteredPin = '';
  String? _errorMessage;
  bool _isVerifying = false;
  late Timer _clockTimer;
  DateTime _currentTime = DateTime.now();
  final FocusNode _keyboardFocusNode = FocusNode();

  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });

    _shakeController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _shakeAnimation = Tween<double>(
      begin: 0,
      end: 12,
    ).chain(CurveTween(curve: Curves.elasticIn)).animate(_shakeController);

    // Auto-focus keyboard for typing PIN immediately
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyboardFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _shakeController.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _onDigitPress(String digit) {
    if (_isVerifying) return;
    if (_enteredPin.length < 4) {
      setState(() {
        _enteredPin += digit;
        _errorMessage = null;
      });

      if (_enteredPin.length == 4) {
        _verifyPin();
      }
    }
  }

  void _onBackspace() {
    if (_isVerifying) return;
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = null;
      });
    }
  }

  void _onClear() {
    if (_isVerifying) return;
    setState(() {
      _enteredPin = '';
      _errorMessage = null;
    });
  }

  Future<void> _verifyPin() async {
    setState(() => _isVerifying = true);

    final staffList = ref.read(staffDirectoryProvider);

    // 1. Online Path: Supabase Server-enforced bcrypt & 5-attempt lockout
    if (SupabaseService.isInitialized) {
      final res = await SupabaseService.verifyStaffPin(pin: _enteredPin);
      if (!mounted) return;
      setState(() => _isVerifying = false);

      if (res.locked) {
        _shake();
        setState(() {
          _enteredPin = '';
          _errorMessage = res.message;
        });
        return;
      }

      if (res.success && res.staff != null) {
        final staffRoleStr = res.staff!['role']?.toString() ?? 'waiter';
        StaffRole resolvedRole = StaffRole.waiter;
        for (final r in StaffRole.values) {
          if (r.name == staffRoleStr) resolvedRole = r;
        }
        final resolvedId = res.staff!['staff_code']?.toString() ?? res.staff!['id']?.toString() ?? 's1';
        final localProfile = staffList.where((s) => s.id == resolvedId).firstOrNull;
        if (localProfile != null && !localProfile.hasTerminalAccess) {
          _shake();
          setState(() {
            _enteredPin = '';
            _errorMessage = 'Dashboard login is disabled for this payroll profile.';
          });
          return;
        }

        final staffMember = (localProfile ?? StaffMember(
          id: resolvedId,
          name: res.staff!['name']?.toString() ?? 'Staff Member',
          role: resolvedRole,
          pin: _enteredPin,
          avatarIcon: res.staff!['avatar_icon']?.toString() ?? '👤',
        )).copyWith(pin: _enteredPin);

        _loginSuccessful(staffMember);
        return;
      }
    }

    // 2. Offline / Local Fallback Path
    setState(() => _isVerifying = false);

    final matched = staffList
        .where((s) => s.isActive && s.hasTerminalAccess && s.pin.isNotEmpty && s.pin == _enteredPin)
        .firstOrNull;
    if (matched != null) {
      _loginSuccessful(matched);
    } else {
      _shake();
      setState(() {
        _enteredPin = '';
        _errorMessage = 'Incorrect PIN! Please try again.';
      });
    }
  }

  void _shake() {
    _shakeController.forward(from: 0.0);
  }

  void _loginSuccessful(StaffMember staff) {
    ref.read(staffSessionProvider.notifier).loginDirect(staff);
    SpeechService.speak('Welcome ${staff.name}!');
    widget.onLoginSuccess?.call(staff);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 950;
    final isCloudConnected = ref.watch(supabaseConnectionProvider);

    return Scaffold(
      backgroundColor: isDark ? AppColors.night : AppColors.cream,
      body: Focus(
        focusNode: _keyboardFocusNode,
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
              _onDigitPress('0');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
              _onDigitPress('1');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
              _onDigitPress('2');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
              _onDigitPress('3');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
              _onDigitPress('4');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
              _onDigitPress('5');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
              _onDigitPress('6');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
              _onDigitPress('7');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
              _onDigitPress('8');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
              _onDigitPress('9');
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.backspace) {
              _onBackspace();
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.escape) {
              _onClear();
              return KeyEventResult.handled;
            } else if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
              if (_enteredPin.length == 4) _verifyPin();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: SafeArea(
          child: isDesktop
              ? _buildDesktopLayout(isDark, isCloudConnected)
              : _buildMobileLayout(isDark, isCloudConnected, screenWidth),
        ),
      ),
    );
  }

  // ==========================================
  // DESKTOP CENTERED HERITAGE TERMINAL LAYOUT
  // ==========================================
  Widget _buildDesktopLayout(bool isDark, bool isCloudConnected) {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Left Showcase: Big Crest Logo, Brand Name, Heritage Seal & Clock
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 44),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _buildBrandShowcase(isDark: isDark, isDesktop: true, screenWidth: 1280),
                            const SizedBox(height: 24),
                            _buildLiveClockPill(isDark, isCloudConnected),
                          ],
                        ),
                      ),
                    ),

                    // Right Showcase: PIN Authentication Card
                    Flexible(
                      flex: 5,
                      child: _buildPinCard(isDark, keySize: 62, cardWidth: 380),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
          child: _buildPinLegend(isDark),
        ),
      ],
    );
  }

  // ==========================================
  // MOBILE / TABLET VERTICAL LAYOUT
  // ==========================================
  Widget _buildMobileLayout(bool isDark, bool isCloudConnected, double screenWidth) {
    final compact = screenWidth < 370;
    final keySize = compact ? 54.0 : 60.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: (constraints.maxHeight - 32).clamp(0.0, double.infinity)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    const SizedBox(height: 4),
                    _buildBrandShowcase(isDark: isDark, isDesktop: false, screenWidth: screenWidth),
                    const SizedBox(height: 12),
                    _buildLiveClockPill(isDark, isCloudConnected),
                    const SizedBox(height: 18),
                    _buildPinCard(
                      isDark,
                      keySize: keySize,
                      cardWidth: (screenWidth - (compact ? 28 : 40)).clamp(272.0, 380.0),
                      compact: compact,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _buildPinLegend(isDark),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // HERO BRAND SHOWCASE (BIGGER LOGO + TITLE)
  // ==========================================
  Widget _buildBrandShowcase({
    required bool isDark,
    required bool isDesktop,
    required double screenWidth,
  }) {
    final settings = ref.watch(settingsProvider);
    final brandName = (settings.restaurantName.trim().isNotEmpty
            ? settings.restaurantName.trim()
            : AppConstants.appName)
        .toUpperCase();
    final brandTagline = settings.tagline.trim().isNotEmpty
        ? settings.tagline.trim()
        : 'POS Terminal & Operations';
    final logoSize = isDesktop ? 132.0 : (screenWidth < 360 ? 84.0 : 102.0);
    final titleSize = isDesktop ? 34.0 : (screenWidth < 360 ? 22.0 : 27.0);
    final titleColor = isDark ? AppColors.parchment : AppColors.maroonDeep;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(isDesktop ? 10 : 7),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppColors.gold.withValues(alpha: isDark ? 0.22 : 0.28),
                AppColors.maroon.withValues(alpha: 0.0),
              ],
            ),
            border: Border.all(
              color: AppColors.bronzeGold.withValues(alpha: 0.45),
              width: 1.5,
            ),
          ),
          child: BrandLogo(
            size: logoSize,
            borderRadius: isDesktop ? 28 : 22,
          ),
        ),
        SizedBox(height: isDesktop ? 20 : 14),
        Text(
          brandName,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTypography.display,
            fontSize: titleSize,
            fontWeight: FontWeight.w700,
            letterSpacing: isDesktop ? 1.8 : 1.2,
            height: 1.15,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.maroon,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.65), width: 1),
              ),
              child: const Text(
                'SINCE 1955',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.gold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            Text(
              brandTagline,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isDesktop ? 13 : 12,
                color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLiveClockPill(bool isDark, bool isCloudConnected) {
    final timeStr = DateFormat('hh:mm:ss a').format(_currentTime);
    final dateStr = DateFormat('EEE, d MMM yyyy').format(_currentTime);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: isDark ? AppColors.nightSurface : AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            timeStr,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isDark ? AppColors.parchment : AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '• $dateStr',
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: (isCloudConnected ? AppColors.income : Colors.orange).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isCloudConnected ? const Color(0xFF10B981) : Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  isCloudConnected ? 'Live' : 'Local',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isCloudConnected ? const Color(0xFF10B981) : Colors.orange.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // PIN PAD & AUTHENTICATION CARD
  // ==========================================
  Widget _buildPinCard(
    bool isDark, {
    required double keySize,
    required double cardWidth,
    bool compact = false,
  }) {
    final pinAccent = isDark ? AppColors.gold : AppColors.maroon;
    return Container(
      width: cardWidth,
      padding: EdgeInsets.all(compact ? 18 : 24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.nightSurface : AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: pinAccent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.lock_outline_rounded, size: 22, color: pinAccent),
          ),
          const SizedBox(height: 10),
          const Text('Enter Staff PIN', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(
            'Enter your 4-digit passcode to unlock',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
            ),
          ),
          const SizedBox(height: 16),

          // Animated PIN Circles with Shake on Error
          AnimatedBuilder(
            animation: _shakeAnimation,
            builder: (ctx, child) {
              return Transform.translate(
                offset: Offset(_shakeAnimation.value * (_shakeController.value < 0.5 ? 1 : -1), 0),
                child: child,
              );
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (index) {
                final isFilled = index < _enteredPin.length;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  margin: const EdgeInsets.symmetric(horizontal: 9),
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFilled
                        ? (_errorMessage != null ? AppColors.expense : pinAccent)
                        : (isDark ? AppColors.nightElevated : AppColors.surfaceSecondary),
                    border: Border.all(
                      color: isFilled
                          ? (_errorMessage != null ? AppColors.expense : pinAccent)
                          : (isDark ? AppColors.darkBorder : AppColors.borderStrong),
                      width: 2,
                    ),
                    boxShadow: isFilled
                        ? [
                            BoxShadow(
                              color: (_errorMessage != null ? AppColors.expense : pinAccent).withValues(alpha: 0.4),
                              blurRadius: 8,
                            ),
                          ]
                        : null,
                  ),
                );
              }),
            ),
          ),

          // Error / Status Message
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 14, color: Colors.red),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(fontSize: 11.5, color: Colors.red, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_isVerifying) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2, color: pinAccent),
                ),
                const SizedBox(width: 8),
                const Text('Verifying passcode...', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
              ],
            ),
          ] else ...[
            const SizedBox(height: 16),
          ],

          // 3x4 Numeric Keypad
          _buildNumericKeypad(isDark, keySize: keySize),
        ],
      ),
    );
  }

  Widget _buildNumericKeypad(bool isDark, {required double keySize}) {
    final rowGap = keySize < 58 ? 10.0 : 12.0;
    final colGap = keySize < 58 ? 12.0 : 16.0;
    return Column(
      children: [
        _buildKeypadRow(['1', '2', '3'], isDark, keySize: keySize, colGap: colGap),
        SizedBox(height: rowGap),
        _buildKeypadRow(['4', '5', '6'], isDark, keySize: keySize, colGap: colGap),
        SizedBox(height: rowGap),
        _buildKeypadRow(['7', '8', '9'], isDark, keySize: keySize, colGap: colGap),
        SizedBox(height: rowGap),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildSpecialKey(
              'C',
              'Clear',
              _onClear,
              isDark,
              keySize: keySize,
              color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
            ),
            SizedBox(width: colGap),
            _buildDigitKey('0', isDark, keySize: keySize),
            SizedBox(width: colGap),
            _buildSpecialKey(
              '⌫',
              'Backspace',
              _onBackspace,
              isDark,
              keySize: keySize,
              color: isDark ? AppColors.gold : AppColors.maroon,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKeypadRow(List<String> digits, bool isDark, {required double keySize, required double colGap}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < digits.length; i++) ...[
          if (i > 0) SizedBox(width: colGap),
          _buildDigitKey(digits[i], isDark, keySize: keySize),
        ],
      ],
    );
  }

  Widget _buildDigitKey(String digit, bool isDark, {required double keySize}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onDigitPress(digit),
        borderRadius: BorderRadius.circular(keySize / 2),
        child: Container(
          width: keySize,
          height: keySize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark ? AppColors.nightElevated : AppColors.surfaceSecondary,
            shape: BoxShape.circle,
            border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand, width: 1.4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            digit,
            style: TextStyle(
              fontSize: keySize < 58 ? 21 : 23,
              fontWeight: FontWeight.bold,
              color: isDark ? AppColors.parchment : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpecialKey(
    String symbol,
    String tooltip,
    VoidCallback onTap,
    bool isDark, {
    required double keySize,
    required Color color,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(keySize / 2),
        child: Container(
          width: keySize,
          height: keySize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark ? AppColors.nightElevated : AppColors.surfaceSecondary,
            shape: BoxShape.circle,
            border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand, width: 1.4),
          ),
          child: Text(
            symbol,
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: color),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // REDESIGNED BOTTOM DEFAULT PINS LEGEND (Terminal Profiles Only)
  // ==========================================
  Widget _buildPinLegend(bool isDark) {
    final terminalProfiles = ref.watch(terminalStaffProvider).where((s) => s.pin.isNotEmpty).take(4).toList();
    Color roleColor(StaffRole r) {
      switch (r) {
        case StaffRole.owner:
          return AppColors.maroon;
        case StaffRole.manager:
          return AppColors.bronzeGold;
        case StaffRole.cashier:
          return AppColors.income;
        case StaffRole.waiter:
          return AppColors.paymentCard;
        case StaffRole.kitchen:
          return AppColors.terracotta;
      }
    }

    final pins = terminalProfiles.isNotEmpty
        ? [
            for (final s in terminalProfiles)
              (role: s.role == StaffRole.manager ? 'Father' : s.displayTitle, pin: s.pin, color: roleColor(s.role)),
          ]
        : const [
            (role: 'Owner', pin: '1234', color: AppColors.maroon),
            (role: 'Father', pin: '9999', color: AppColors.bronzeGold),
            (role: 'Manager', pin: '2222', color: AppColors.income),
            (role: 'Waiter', pin: '1001', color: AppColors.paymentCard),
          ];

    return Container(
      constraints: const BoxConstraints(maxWidth: 780),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.nightSurface.withValues(alpha: 0.9) : AppColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.darkBorder : AppColors.sand),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'DEFAULT STAFF PINS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: isDark ? AppColors.parchmentSecondary : AppColors.warmGray,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final p in pins)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.nightElevated : AppColors.cream,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: (isDark ? AppColors.gold : p.color).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: p.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        p.role,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.parchmentSecondary : AppColors.ink,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        p.pin,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isDark ? AppColors.gold : p.color,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
