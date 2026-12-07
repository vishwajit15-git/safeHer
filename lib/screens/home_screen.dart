import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:safe_her_ai/models/trusted_contact.dart';
import 'package:safe_her_ai/screens/contacts_screen.dart';
import 'package:safe_her_ai/services/contact_storage_service.dart';
import 'package:safe_her_ai/services/location_service.dart';
import 'package:safe_her_ai/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Root 2-tab shell: Home (GPS + SOS trigger) and Contacts.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: _currentIndex,
        children: const [
          _HomeTab(),
          ContactsScreen(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(
              color: AppColors.border,
              width: AppTheme.borderWidth,
            ),
          ),
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            height: 78,
            backgroundColor: AppColors.surface,
            elevation: 0,
            indicatorColor: AppColors.primaryMuted,
            iconTheme: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return IconThemeData(
                size: 28,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              );
            }),
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) =>
                setState(() => _currentIndex = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.shield_outlined),
                selectedIcon: Icon(Icons.shield),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.contacts_outlined),
                selectedIcon: Icon(Icons.contacts),
                label: 'Contacts',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const String _locationPrefKey = 'location_tracking_enabled';
  static const Duration _pollInterval = Duration(seconds: 5);

  final LocationService _locationService = LocationService();
  final ContactStorageService _contactStorage = ContactStorageService();

  late final AnimationController _holdController;
  Timer? _locationTimer;
  LocationResult? _locationResult;
  bool _locationEnabled = true;
  bool _isInitialLocating = true;
  bool _isFetching = false;
  bool _sosDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_sosDialogOpen) {
          _holdController.reset();
          _triggerSosDialog();
        }
      });

    _initLocationPreference();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopLocationTimer();
    _holdController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncWithDeviceLocation();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _stopLocationTimer();
    }
  }

  Future<void> _syncWithDeviceLocation() async {
    final prefs = await SharedPreferences.getInstance();
    final wantEnabled = prefs.getBool(_locationPrefKey) ?? true;
    if (!wantEnabled) return;

    final serviceEnabled = await _locationService.isServiceEnabled();
    final permission = await _locationService.checkPermission();
    final hasPermission = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    if (!mounted) return;

    if (serviceEnabled && hasPermission) {
      if (!_locationEnabled) {
        setState(() {
          _locationEnabled = true;
          _isInitialLocating = _locationResult == null;
        });
      }
      _startLocationPolling(immediate: true);
    } else {
      _stopLocationTimer();
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
        _locationResult = null;
      });
    }
  }

  Future<void> _initLocationPreference() async {
    final prefs = await SharedPreferences.getInstance();
    final wantEnabled = prefs.getBool(_locationPrefKey) ?? true;
    if (!mounted) return;

    if (!wantEnabled) {
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
      });
      return;
    }

    await _syncWithDeviceLocation();
    if (mounted && !_locationEnabled) {
      // First launch or permission not yet granted: trigger permission flow.
      await _toggleLocation(true);
    }
  }

  void _startLocationPolling({required bool immediate}) {
    _stopLocationTimer();
    if (immediate) {
      _fetchLocation(showLoading: _locationResult == null);
    }
    _locationTimer = Timer.periodic(_pollInterval, (_) {
      if (_locationEnabled) {
        _fetchLocation(showLoading: false);
      }
    });
  }

  void _stopLocationTimer() {
    _locationTimer?.cancel();
    _locationTimer = null;
  }

  Future<void> _toggleLocation(bool enabled) async {
    final messenger = ScaffoldMessenger.of(context);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    if (!enabled) {
      await prefs.setBool(_locationPrefKey, false);
      _stopLocationTimer();
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
        _locationResult = null;
      });
      return;
    }

    var permission = await _locationService.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _locationService.requestPermission();
    }

    if (!mounted) return;

    if (permission == LocationPermission.denied) {
      await prefs.setBool(_locationPrefKey, false);
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
        _locationResult = null;
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Location permission is required.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (permission == LocationPermission.deniedForever) {
      await prefs.setBool(_locationPrefKey, true);
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
        _locationResult = null;
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enable location permission in phone settings.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _locationService.openAppSettings();
      return;
    }

    final serviceEnabled = await _locationService.isServiceEnabled();
    if (!mounted) return;

    if (!serviceEnabled) {
      await prefs.setBool(_locationPrefKey, true);
      setState(() {
        _locationEnabled = false;
        _isInitialLocating = false;
        _locationResult = null;
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Turn on phone location in settings.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _locationService.openLocationSettings();
      return;
    }

    await prefs.setBool(_locationPrefKey, true);
    setState(() {
      _locationEnabled = true;
      _isInitialLocating = true;
    });
    _startLocationPolling(immediate: true);
  }

  Future<void> _fetchLocation({required bool showLoading}) async {
    if (_isFetching || !_locationEnabled) return;
    _isFetching = true;

    if (showLoading && mounted) {
      setState(() => _isInitialLocating = true);
    }

    try {
      final result = await _locationService.getCurrentLocation();
      if (!mounted || !_locationEnabled) return;

      if (result.status == LocationStatus.serviceDisabled ||
          result.status == LocationStatus.permissionDenied ||
          result.status == LocationStatus.permissionDeniedForever) {
        _stopLocationTimer();
        setState(() {
          _locationEnabled = false;
          _isInitialLocating = false;
          _locationResult = null;
        });
        return;
      }

      setState(() {
        _locationResult = result;
        _isInitialLocating = false;
      });
    } finally {
      _isFetching = false;
    }
  }

  String _buildSmsPayload(LocationSnapshot? snapshot) {
    if (!_locationEnabled) {
      return 'EMERGENCY SOS from SafeHer AI. I need help. '
          'Location tracking is turned off.';
    }
    if (snapshot == null) {
      return 'EMERGENCY SOS from SafeHer AI. I need help. '
          'Location unavailable at time of alert.';
    }

    final accuracy = snapshot.accuracyMeters.round();
    return 'EMERGENCY SOS from SafeHer AI. I need help.\n'
        'Coordinates: ${snapshot.formattedCoordinates} (accuracy ~${accuracy}m)\n'
        'Map: ${snapshot.mapsUrl}';
  }

  Future<void> _triggerSosDialog() async {
    _sosDialogOpen = true;
    final contacts = await _contactStorage.loadContacts();
    if (!mounted) {
      _sosDialogOpen = false;
      return;
    }

    final smsPayload = _buildSmsPayload(_locationResult?.snapshot);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _SosCountdownDialog(
        smsPayload: smsPayload,
        contacts: contacts,
      ),
    );

    _sosDialogOpen = false;
  }

  void _onHoldStart() {
    if (_sosDialogOpen) return;
    _holdController.forward(from: 0);
  }

  void _onHoldEnd() {
    if (_holdController.isAnimating) {
      _holdController.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasLock = _locationEnabled &&
        !_isInitialLocating &&
        (_locationResult?.hasLocation ?? false);

    final Color indicatorColor;
    if (!_locationEnabled) {
      indicatorColor = AppColors.textSecondary;
    } else if (_isInitialLocating) {
      indicatorColor = AppColors.warning;
    } else {
      indicatorColor = hasLock ? AppColors.success : AppColors.error;
    }

    final snapshot = _locationResult?.snapshot;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('SafeHer AI'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: AppTheme.surfaceDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: indicatorColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Location services',
                            style: textTheme.labelLarge,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Switch(
                          value: _locationEnabled,
                          onChanged: _toggleLocation,
                          activeThumbColor: AppColors.onPrimary,
                          activeTrackColor: AppColors.primary,
                          inactiveThumbColor: AppColors.textSecondary,
                          inactiveTrackColor: AppColors.background,
                          trackOutlineColor: WidgetStateProperty.all(
                            AppColors.border,
                          ),
                        ),
                      ],
                    ),
                    if (_locationEnabled && snapshot != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${snapshot.formattedCoordinates} • ${snapshot.accuracyMeters.round()}m',
                        style: textTheme.bodyMedium?.copyWith(fontSize: 12.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RepaintBoundary(
                        child: GestureDetector(
                          onTapDown: (_) => _onHoldStart(),
                          onTapUp: (_) => _onHoldEnd(),
                          onTapCancel: _onHoldEnd,
                          child: AnimatedBuilder(
                          animation: _holdController,
                          builder: (context, child) {
                            return SizedBox(
                              width: 212,
                              height: 212,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 212,
                                    height: 212,
                                    child: CircularProgressIndicator(
                                      value: _holdController.value,
                                      strokeWidth: 5,
                                      backgroundColor: AppColors.border,
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                        AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  child!,
                                ],
                              ),
                            );
                          },
                          child: Container(
                            width: 188,
                            height: 188,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(20),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'SOS',
                                  style: TextStyle(
                                    color: AppColors.onPrimary,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                                SizedBox(height: 6),
                                Text(
                                  'SOS — HOLD 2 SEC',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.onPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Press and hold for 2 seconds to prepare an emergency alert',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SosCountdownDialog extends StatefulWidget {
  const _SosCountdownDialog({
    required this.smsPayload,
    required this.contacts,
  });

  final String smsPayload;
  final List<TrustedContact> contacts;

  @override
  State<_SosCountdownDialog> createState() => _SosCountdownDialogState();
}

class _SosCountdownDialogState extends State<_SosCountdownDialog> {
  static const int _initialSeconds = 5;
  int _secondsRemaining = _initialSeconds;
  Timer? _timer;
  bool _dispatched = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() {
          _secondsRemaining = 0;
          _dispatched = true;
        });
      } else {
        setState(() {
          _secondsRemaining -= 1;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      backgroundColor: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        side: const BorderSide(
          color: AppColors.border,
          width: AppTheme.borderWidth,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _dispatched
                  ? 'SOS Alert Ready'
                  : 'Sending SOS in ${_secondsRemaining}s',
              style: textTheme.titleLarge?.copyWith(
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text('SMS Payload', style: textTheme.labelLarge),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: AppTheme.surfaceDecoration(
                color: AppColors.background,
                radius: AppTheme.radiusSm,
              ),
              child: SelectableText(
                widget.smsPayload,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Recipients (${widget.contacts.length})',
              style: textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            if (widget.contacts.isEmpty)
              Text(
                'No trusted contacts saved. Add contacts in the Contacts tab.',
                style: textTheme.bodyMedium,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 140),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.contacts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final contact = widget.contacts[index];
                    return Text(
                      '${contact.name} (${contact.relationship}) • ${contact.phoneNumber}',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                _dispatched ? 'Close' : "Cancel — I'm safe",
              ),
            ),
          ],
        ),
      ),
    );
  }
}
