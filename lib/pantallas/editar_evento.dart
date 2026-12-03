import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../almacen.dart';
import '../estilo_evento.dart';
import '../formato.dart';
import '../modelos.dart';
import '../tema.dart';

/// Edita nombre, lugar, fecha, colores e imagen de un evento.
/// Los códigos QR no cambian: dependen del evento y del estudiante, no de
/// su nombre ni de sus colores.
class EditarEvento extends StatefulWidget {
  final String eventoId;
  const EditarEvento({super.key, required this.eventoId});

  @override
  State<EditarEvento> createState() => _EditarEventoState();
}

class _EditarEventoState extends State<EditarEvento> {
  late final TextEditingController _nombre;
  late final TextEditingController _lugar;
  late DateTime _fecha;
  late int _c1;
  late int _c2;
  Uint8List? _nuevaImagen;
  bool _quitarImagen = false;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final ev = Almacen.i.eventoPorId(widget.eventoId)!;
    _nombre = TextEditingController(text: ev.nombre);
    _lugar = TextEditingController(text: ev.lugar);
    _fecha = ev.fecha;
    _c1 = ev.color1;
    _c2 = ev.color2;
  }

  @override
  void dispose() {
    _nombre.dispose();
    _lugar.dispose();
    super.dispose();
  }

  /// Abre la galería, reduce la imagen a 600 px como máximo y la guarda en
  /// PNG para que funcione igual en la app, en las imágenes y en los PDF.
  Future<void> _elegirImagen() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = (await codec.getNextFrame()).image;
      final escala = 600 / (frame.width > frame.height ? frame.width : frame.height);
      ui.Image imagen = frame;
      if (escala < 1) {
        final reducido = await ui.instantiateImageCodec(
          bytes,
          targetWidth: (frame.width * escala).round(),
          targetHeight: (frame.height * escala).round(),
        );
        imagen = (await reducido.getNextFrame()).image;
      }
      final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
      if (png == null || !mounted) return;
      setState(() {
        _nuevaImagen = png.buffer.asUint8List();
        _quitarImagen = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No se pudo usar esa imagen: $e')));
      }
    }
  }

  Future<void> _guardar(Evento ev) async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Escribe el nombre del evento.')));
      return;
    }
    setState(() => _guardando = true);
    final a = Almacen.i;
    a.actualizarEvento(ev,
        nombre: nombre,
        lugar: _lugar.text.trim(),
        fecha: _fecha,
        color1: _c1,
        color2: _c2);
    if (_nuevaImagen != null) {
      await a.definirImagen(ev, _nuevaImagen!);
    } else if (_quitarImagen) {
      a.quitarImagen(ev);
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Evento guardado. Si ya lo pasaste a otros celulares, '
          'vuelve a enviarlo para que se actualicen.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final a = Almacen.i;
    final ev = a.eventoPorId(widget.eventoId);
    if (ev == null) return const Scaffold(body: SizedBox.shrink());

    final tieneImagen = _nuevaImagen != null ||
        (!_quitarImagen && (a.assetImagen(ev) != null || a.archivoImagen(ev) != null));
    final Widget imagen = _nuevaImagen != null
        ? Image.memory(_nuevaImagen!, height: 64, fit: BoxFit.contain)
        : (_quitarImagen
            ? const SizedBox.shrink()
            : ImagenEvento(evento: ev, alto: 64));

    return Scaffold(
      appBar: AppBar(title: const Text('Editar evento')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // Vista previa
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: Color(_c1),
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _nombre.text.isEmpty ? 'Nombre del evento' : _nombre.text,
                          style: TextStyle(
                            fontFamily: 'BarlowCondensed',
                            fontWeight: FontWeight.w700,
                            fontSize: 22,
                            height: 1.1,
                            color: textoSobre(Color(_c1)),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            imagen,
                            const SizedBox(width: 4),
                            const EscudoEscuela(tamano: 48),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 8, child: ColoredBox(color: Color(_c2))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Row(
                    children: [
                      Text(fechaLarga(_fecha),
                          style: const TextStyle(color: Paleta.pizarra)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Color(_c2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Pase 1 de 2',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: textoSobre(Color(_c2)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _nombre,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nombre del evento'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _lugar,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Lugar (opcional)'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final elegida = await showDatePicker(
                context: context,
                initialDate: _fecha,
                firstDate: DateTime(2025),
                lastDate: DateTime.now().add(const Duration(days: 730)),
              );
              if (elegida != null) setState(() => _fecha = elegida);
            },
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(fechaLarga(_fecha)),
          ),
          const SizedBox(height: 22),
          _SelectorColor(
            titulo: 'Color principal',
            valor: _c1,
            alElegir: (v) => setState(() => _c1 = v),
          ),
          const SizedBox(height: 16),
          _SelectorColor(
            titulo: 'Color secundario',
            valor: _c2,
            alElegir: (v) => setState(() => _c2 = v),
          ),
          const SizedBox(height: 22),
          const Text(
            'Imagen del evento',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: Paleta.tinta,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Un escudo o logo según el motivo. Aparece en el evento, en los '
            'pases y en los PDF, junto al escudo de la escuela.',
            style: TextStyle(color: Paleta.pizarra, height: 1.35),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _elegirImagen,
                  icon: const Icon(Icons.image_outlined),
                  label: Text(tieneImagen ? 'Cambiar imagen' : 'Elegir imagen'),
                ),
              ),
              if (tieneImagen) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () => setState(() {
                    _nuevaImagen = null;
                    _quitarImagen = true;
                  }),
                  child: const Text('Quitar'),
                ),
              ],
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _guardando ? null : () => _guardar(ev),
            child: Text(_guardando ? 'Guardando' : 'Guardar cambios'),
          ),
        ),
      ),
    );
  }
}

class _SelectorColor extends StatelessWidget {
  final String titulo;
  final int valor;
  final ValueChanged<int> alElegir;

  const _SelectorColor({
    required this.titulo,
    required this.valor,
    required this.alElegir,
  });

  @override
  Widget build(BuildContext context) {
    String? nombre;
    for (final (n, v) in coloresDisponibles) {
      if (v == valor) nombre = n;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          nombre == null ? titulo : '$titulo: $nombre',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: Paleta.tinta,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (n, v) in coloresDisponibles)
              Tooltip(
                message: n,
                child: InkResponse(
                  onTap: () => alElegir(v),
                  radius: 26,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Color(v),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: v == valor ? Paleta.tinta : Paleta.linea,
                        width: v == valor ? 3 : 1,
                      ),
                    ),
                    child: v == valor
                        ? Icon(Icons.check, color: textoSobre(Color(v)))
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
