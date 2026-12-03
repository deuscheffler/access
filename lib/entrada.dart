import 'package:flutter/services.dart';

/// Recibe lo que llega desde otras apps: un archivo de evento abierto desde
/// WhatsApp o un mensaje compartido con Omega Access.
class EntradaExterna {
  static const _canal = MethodChannel('omega/entrada');

  static Future<void> escuchar(void Function(String texto) alRecibir) async {
    _canal.setMethodCallHandler((llamada) async {
      final t = llamada.arguments;
      if (llamada.method == 'nuevo' && t is String && t.isNotEmpty) {
        alRecibir(t);
      }
      return null;
    });
    try {
      final t = await _canal.invokeMethod<String>('pendiente');
      if (t != null && t.isNotEmpty) alRecibir(t);
    } catch (_) {
      // Plataforma sin canal nativo: no hay nada que recibir.
    }
  }
}
