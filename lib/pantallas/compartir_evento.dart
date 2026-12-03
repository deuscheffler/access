import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../almacen.dart';
import '../codigo_qr.dart';
import '../estilo_evento.dart';
import '../formato.dart';
import '../modelos.dart';
import '../tema.dart';

// =============================================================
// Enviar
// =============================================================

String _nombreArchivo(String nombre) {
  var s = normalizar(nombre)
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  if (s.length > 40) s = s.substring(0, 40);
  return 'Evento_$s.json';
}

/// Archivo con el evento completo, incluida su imagen si se eligió en este
/// celular. En el otro celular se abre desde WhatsApp con Omega Access.
Future<void> enviarArchivoEvento(Evento ev) async {
  final a = Almacen.i;
  // Las imágenes que vienen con la app no hace falta enviarlas.
  final Uint8List? png = await a.archivoImagen(ev)?.readAsBytes();
  final dir = await getTemporaryDirectory();
  final archivo = File('${dir.path}/${_nombreArchivo(ev.nombre)}');
  await archivo.writeAsString(codificarArchivoEvento(ev, png));
  await Share.shareXFiles(
    [XFile(archivo.path, mimeType: 'application/json')],
    text: 'Evento «${ev.nombre}» para Omega Access. En el otro celular, toca '
        'este archivo en WhatsApp y ábrelo con Omega Access.',
  );
}

/// Mensaje de texto con el código del evento (sin imagen personalizada).
Future<void> enviarMensajeEvento(Evento ev) async {
  await Share.share(
    'Evento para Omega Access: ${ev.nombre}, ${fechaLarga(ev.fecha)}.\n'
    'En el otro celular, copia este mensaje completo, abre Omega Access, '
    'toca «Agregar evento» y luego «Pegar código copiado».\n\n'
    '${codificarEvento(ev)}',
  );
}

// =============================================================
// Recibir
// =============================================================

/// Interpreta un archivo de evento, un mensaje con código o el texto de un
/// QR, pide confirmación y agrega el evento. Devuelve el evento agregado.
Future<Evento?> procesarEntrada(BuildContext context, String texto) async {
  Evento? ev;
  Uint8List? png;
  if (pareceArchivoEvento(texto)) {
    final r = leerArchivoEvento(texto);
    if (r != null) {
      ev = r.$1;
      png = r.$2;
    }
  } else {
    final codigo = extraerCodigoEvento(texto);
    if (codigo != null) ev = leerEvento(codigo);
  }
  if (ev == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Lo recibido no es un evento de Omega Access para esta '
          'institución.'),
    ));
    return null;
  }

  final a = Almacen.i;
  final existe = a.eventoPorId(ev.id) != null;
  final estudiantes = a.contarParticipantes(ev.cursos);
  final recibido = ev;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(existe ? 'Actualizar evento' : 'Agregar evento'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            recibido.nombre,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              color: colorLegible(Color(recibido.color1)),
            ),
          ),
          const SizedBox(height: 4),
          Text(fechaLarga(recibido.fecha)),
          Text('${recibido.cursos.length} cursos, $estudiantes estudiantes, '
              '${recibido.pasesPorPersona} pases por estudiante.'),
          if (existe)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Este celular ya tiene el evento: se actualizarán sus datos. '
                'Los ingresos registrados no se pierden.',
                style: TextStyle(color: Paleta.pizarra),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(existe ? 'Actualizar' : 'Agregar'),
        ),
      ],
    ),
  );
  if (ok != true) return null;
  await a.importarEvento(recibido, imagenPng: png);
  return recibido;
}

// =============================================================
// Pantalla: pasar el evento a otro celular
// =============================================================

class PaginaCompartirEvento extends StatefulWidget {
  final String eventoId;
  const PaginaCompartirEvento({super.key, required this.eventoId});

  @override
  State<PaginaCompartirEvento> createState() => _PaginaCompartirEventoState();
}

class _PaginaCompartirEventoState extends State<PaginaCompartirEvento> {
  bool _trabajando = false;

  Future<void> _hacer(Future<void> Function() tarea) async {
    setState(() => _trabajando = true);
    try {
      await tarea();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No se pudo compartir: $e')));
      }
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = Almacen.i;
    final ev = a.eventoPorId(widget.eventoId);
    if (ev == null) return const Scaffold(body: SizedBox.shrink());
    final imagenPropia = a.archivoImagen(ev) != null;
    final avisoImagen = imagenPropia
        ? ' La imagen elegida en este celular no viaja por el código.'
        : '';

    return Scaffold(
      appBar: AppBar(title: const Text('Pasar a otro celular')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          BandaEvento(evento: ev),
          const SizedBox(height: 18),
          const _Titulo('Por WhatsApp'),
          _Opcion(
            icono: Icons.description_outlined,
            titulo: 'Enviar archivo del evento',
            texto: 'Lleva todo, también colores e imagen. En el otro celular, '
                'toca el archivo en WhatsApp y elige abrirlo con Omega Access.',
            boton: 'Enviar archivo',
            destacado: true,
            alTocar: _trabajando ? null : () => _hacer(() => enviarArchivoEvento(ev)),
          ),
          const SizedBox(height: 10),
          _Opcion(
            icono: Icons.sms_outlined,
            titulo: 'Enviar como mensaje',
            texto: imagenPropia
                ? 'Lleva el evento y sus colores, pero no la imagen elegida en '
                    'este celular. En el otro, copia el mensaje y toca «Pegar '
                    'código copiado» al agregar un evento.'
                : 'En el otro celular, copia el mensaje completo y toca «Pegar '
                    'código copiado» al agregar un evento.',
            boton: 'Enviar mensaje',
            alTocar: _trabajando ? null : () => _hacer(() => enviarMensajeEvento(ev)),
          ),
          const SizedBox(height: 22),
          const _Titulo('Con la cámara, si los celulares están juntos'),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                QrImageView(
                  data: codificarEvento(ev),
                  version: QrVersions.auto,
                  size: 280,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Paleta.tinta,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Paleta.tinta,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'En el otro celular, toca «Agregar evento» y apunta la cámara '
                  'a este código.$avisoImagen',
                  style: const TextStyle(color: Paleta.pizarra, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Si cambias los cursos, los pases por estudiante, los colores o la '
            'imagen, vuelve a enviar el evento para actualizar los demás '
            'celulares. Los ingresos ya registrados no se pierden.',
            style: TextStyle(fontSize: 13.5, height: 1.4, color: Paleta.pizarra),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          texto,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: Paleta.tinta,
          ),
        ),
      );
}

class _Opcion extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String texto;
  final String boton;
  final bool destacado;
  final VoidCallback? alTocar;

  const _Opcion({
    required this.icono,
    required this.titulo,
    required this.texto,
    required this.boton,
    required this.alTocar,
    this.destacado = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icono, color: Paleta.tinta),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: Paleta.tinta,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(texto,
              style: const TextStyle(color: Paleta.pizarra, height: 1.35)),
          const SizedBox(height: 12),
          destacado
              ? FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Paleta.paso),
                  onPressed: alTocar,
                  icon: const Icon(Icons.send),
                  label: Text(boton),
                )
              : OutlinedButton.icon(
                  onPressed: alTocar,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(boton),
                ),
        ],
      ),
    );
  }
}

// =============================================================
// Pantalla: agregar un evento recibido
// =============================================================

class PaginaAgregarEvento extends StatefulWidget {
  /// Se llama con el evento agregado, para abrir su detalle.
  final void Function(Evento ev) alAgregar;
  const PaginaAgregarEvento({super.key, required this.alAgregar});

  @override
  State<PaginaAgregarEvento> createState() => _PaginaAgregarEventoState();
}

class _PaginaAgregarEventoState extends State<PaginaAgregarEvento> {
  final MobileScannerController _camara = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _ocupado = false;
  String? _aviso;

  @override
  void dispose() {
    _camara.dispose();
    super.dispose();
  }

  Future<void> _procesar(String texto) async {
    if (_ocupado) return;
    _ocupado = true;
    final ev = await procesarEntrada(context, texto);
    if (!mounted) return;
    if (ev != null) {
      Navigator.of(context).pop();
      widget.alAgregar(ev);
    } else {
      // Pausa breve para no repetir el mismo código de inmediato.
      await Future<void>.delayed(const Duration(seconds: 2));
      _ocupado = false;
    }
  }

  void _alDetectar(BarcodeCapture captura) {
    if (_ocupado || captura.barcodes.isEmpty) return;
    final valor = captura.barcodes.first.rawValue ?? '';
    if (!pareceEvento(valor)) {
      setState(() => _aviso = 'Ese código es un pase u otro QR. Apunta al '
          'código de «Pasar este evento a otro celular».');
      return;
    }
    _procesar(valor);
  }

  Future<void> _pegar() async {
    final datos = await Clipboard.getData(Clipboard.kTextPlain);
    final texto = datos?.text ?? '';
    if (texto.trim().isEmpty) {
      setState(() => _aviso = 'No hay nada copiado. En WhatsApp, mantén '
          'presionado el mensaje del evento y toca Copiar.');
      return;
    }
    await _procesar(texto);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Agregar evento'),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(controller: _camara, onDetect: _alDetectar),
          ),
          Align(
            alignment: const Alignment(0, -0.35),
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _aviso ??
                          'Apunta al código del otro celular, o pega el '
                              'mensaje del evento que te enviaron por WhatsApp.',
                      style: TextStyle(
                        height: 1.35,
                        color: _aviso == null ? Paleta.tinta : Paleta.alto,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _pegar,
                      icon: const Icon(Icons.content_paste),
                      label: const Text('Pegar código copiado'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Si te enviaron un archivo, tócalo en WhatsApp y elige '
                      'abrirlo con Omega Access.',
                      style: TextStyle(fontSize: 13, color: Paleta.pizarra),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
