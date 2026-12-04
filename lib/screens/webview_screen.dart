import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/security_service.dart';

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> with WidgetsBindingObserver {
  InAppWebViewController? _webController;
  PullToRefreshController? _pullToRefreshController;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  double _progress = 0;
  bool _isOffline = false;
  bool _hasError = false;
  bool _isLocked = false;
  bool _isCompromised = false;
  String? _compromisedReason;
  DateTime? _pausedAt;
  DateTime? _lastBackPressed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _pullToRefreshController = PullToRefreshController(
      settings: PullToRefreshSettings(color: AppConfig.primaryColor),
      onRefresh: () async {
        await _webController?.reload();
      },
    );

    _initSecurityAndNetwork();
  }

  Future<void> _initSecurityAndNetwork() async {
    // 1. Cek integritas perangkat (root / debugger)
    if (AppConfig.blockRootedDevice) {
      final integrity = await SecurityService.checkDeviceIntegrity();
      if (integrity.isCompromised && mounted) {
        setState(() {
          _isCompromised = true;
          _compromisedReason = integrity.reason;
        });
        return;
      }
    }

    // 2. Pantau status koneksi internet
    final initial = await Connectivity().checkConnectivity();
    if (mounted) {
      setState(() {
        _isOffline = initial.every((r) => r == ConnectivityResult.none);
      });
    }
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (mounted && offline != _isOffline) {
        setState(() => _isOffline = offline);
        if (!offline && _hasError) {
          _hasError = false;
          _webController?.reload();
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _pausedAt != null) {
      final elapsed = DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (elapsed >= AppConfig.lockTimeout && !_isCompromised) {
        _lockAndAuthenticate();
      }
    }
  }

  Future<void> _lockAndAuthenticate() async {
    if (!mounted) return;
    setState(() => _isLocked = true);
    final ok = await SecurityService.authenticateUser();
    if (ok && mounted) {
      setState(() => _isLocked = false);
    }
  }

  Future<void> _handleBackPress() async {
    if (_webController != null && await _webController!.canGoBack()) {
      await _webController!.goBack();
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tekan kembali sekali lagi untuk keluar'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }
    SystemNavigator.pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isCompromised) {
      return _buildSecurityBlockScreen();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackPress();
      },
      child: Scaffold(
        backgroundColor: AppConfig.primaryColor,
        body: SafeArea(
          child: Stack(
            children: [
              // Main Secure WebView
              InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(AppConfig.baseUrl)),
                pullToRefreshController: _pullToRefreshController,
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  geolocationEnabled: true,
                  mediaPlaybackRequiresUserGesture: false,
                  allowsInlineMediaPlayback: true,
                  supportZoom: false,
                  useShouldOverrideUrlLoading: true,
                  useOnDownloadStart: true,
                  mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                  allowFileAccessFromFileURLs: false,
                  allowUniversalAccessFromFileURLs: false,
                  thirdPartyCookiesEnabled: false,
                  safeBrowsingEnabled: true,
                  applicationNameForUserAgent: 'AquataraEDU-Mobile/1.0',
                ),
                onWebViewCreated: (controller) {
                  _webController = controller;
                },
                onProgressChanged: (controller, progress) {
                  setState(() => _progress = progress / 100.0);
                  if (progress == 100) {
                    _pullToRefreshController?.endRefreshing();
                  }
                },
                onReceivedError: (controller, request, error) {
                  if (request.isForMainFrame == true) {
                    _pullToRefreshController?.endRefreshing();
                    setState(() => _hasError = true);
                  }
                },
                onReceivedServerTrustAuthRequest: (controller, challenge) async {
                  // TOLAK sertifikat SSL tidak valid (cegah MITM / proxy)
                  return ServerTrustAuthResponse(
                    action: ServerTrustAuthResponseAction.CANCEL,
                  );
                },
                shouldOverrideUrlLoading: (controller, navigationAction) async {
                  final webUri = navigationAction.request.url;
                  if (webUri == null) return NavigationActionPolicy.CANCEL;
                  final uri = Uri.parse(webUri.toString());

                  // Izinkan navigasi hanya ke domain resmi AquataraEDU (HTTPS)
                  if (SecurityService.isAllowedWebViewUrl(uri)) {
                    return NavigationActionPolicy.ALLOW;
                  }

                  // Buka tautan eksternal resmi (WA, Xendit, tel, mailto) di luar WebView
                  if (SecurityService.isAllowedExternalUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                    return NavigationActionPolicy.CANCEL;
                  }

                  // Blokir domain asing / HTTP tidak aman
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Akses ke tautan luar diblokir demi keamanan.'),
                      ),
                    );
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onDownloadStartRequest: (controller, downloadRequest) async {
                  // Buka PDF Rapor / Kuitansi / Excel via browser sistem untuk diunduh
                  final uri = Uri.parse(downloadRequest.url.toString());
                  if (SecurityService.isAllowedWebViewUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                onPermissionRequest: (controller, request) async {
                  // Minta izin kamera native saat buka Scanner QR / Absen QR Sekolah
                  final wantsCamera = request.resources.contains(PermissionResourceType.CAMERA);
                  if (wantsCamera) {
                    final status = await Permission.camera.request();
                    if (!status.isGranted) {
                      return PermissionResponse(
                        resources: request.resources,
                        action: PermissionResponseAction.DENY,
                      );
                    }
                  }
                  return PermissionResponse(
                    resources: request.resources,
                    action: PermissionResponseAction.GRANT,
                  );
                },
                onGeolocationPermissionsShowPrompt: (controller, origin) async {
                  // Minta izin GPS native untuk fitur Absen Scan QR Sekolah (cek GPS)
                  final status = await Permission.locationWhenInUse.request();
                  return GeolocationPermissionShowPromptResponse(
                    origin: origin,
                    allow: status.isGranted,
                    retain: true,
                  );
                },
              ),

              // Progress bar tipis di atas
              if (_progress < 1.0 && !_isOffline && !_hasError)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 3,
                    backgroundColor: Colors.transparent,
                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),

              // Halaman Offline / Gagal Muat
              if (_isOffline || _hasError) _buildOfflineOverlay(),

              // Halaman Kunci Biometrik
              if (_isLocked) _buildBiometricLockOverlay(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOfflineOverlay() {
    return Container(
      color: Colors.white,
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset('assets/icon/aquatara_icon.png', width: 84, height: 84),
          const SizedBox(height: 24),
          Text(
            _isOffline ? 'Tidak Ada Koneksi Internet' : 'Gagal Memuat Halaman',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppConfig.darkColor,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pastikan koneksi internet HP Anda aktif, lalu coba muat ulang AquataraEDU.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppConfig.primaryColor,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            ),
            onPressed: () {
              setState(() => _hasError = false);
              _webController?.reload();
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Coba Lagi'),
          ),
        ],
      ),
    );
  }

  Widget _buildBiometricLockOverlay() {
    return Container(
      color: AppConfig.primaryColor,
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Image.asset('assets/icon/aquatara_icon.png', width: 64, height: 64),
          ),
          const SizedBox(height: 24),
          const Text(
            'AquataraEDU Terkunci',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Verifikasi sidik jari atau kunci layar untuk melanjutkan.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Color(0xFFDBEAFE)),
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppConfig.primaryColor,
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
            ),
            onPressed: _lockAndAuthenticate,
            icon: const Icon(Icons.fingerprint),
            label: const Text('Buka Kunci', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityBlockScreen() {
    return Scaffold(
      backgroundColor: AppConfig.darkColor,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.gpp_bad_rounded, color: Color(0xFFEF4444), size: 76),
              const SizedBox(height: 20),
              const Text(
                'Keamanan Perangkat Ditolak',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _compromisedReason ??
                    'Aplikasi tidak dapat dijalankan pada perangkat yang dimodifikasi.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Color(0xFFCBD5E1)),
              ),
              const SizedBox(height: 28),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white38),
                ),
                onPressed: () => SystemNavigator.pop(),
                child: const Text('Tutup Aplikasi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
