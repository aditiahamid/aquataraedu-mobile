import 'package:flutter/material.dart';

class AppConfig {
  static const String appName = 'AquataraEDU';
  static const String baseUrl = 'https://aquataraedu.poyyoutech.id/';
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color darkColor = Color(0xFF0F172A);

  /// Strict domain whitelist: WebView hanya boleh memuat domain resmi ini.
  static const Set<String> allowedHosts = {
    'aquataraedu.poyyoutech.id',
    'www.aquataraedu.poyyoutech.id',
  };

  /// Domain pembayaran resmi yang diizinkan terbuka di browser eksternal.
  static const Set<String> externalAllowedHosts = {
    'wa.me',
    'api.whatsapp.com',
    'checkout.xendit.co',
    'checkout-staging.xendit.co',
  };

  /// Durasi idle di background sebelum biometric lock aktif kembali.
  static const Duration lockTimeout = Duration(minutes: 3);

  /// Set true untuk memblokir perangkat yang di-root / debugger aktif.
  static const bool blockRootedDevice = true;
}
