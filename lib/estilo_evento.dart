import 'package:flutter/material.dart';

import 'almacen.dart';
import 'formato.dart';
import 'modelos.dart';
import 'tema.dart';

/// Colores que se pueden elegir para un evento.
const List<(String, int)> coloresDisponibles = [
  ('Azul', 0xFF1F4E9E),
  ('Rojo', 0xFFD0202E),
  ('Verde', 0xFF109B4E),
  ('Turquesa', 0xFF0097A7),
  ('Celeste', 0xFF2E9BD6),
  ('Amarillo', 0xFFF2B705),
  ('Naranja', 0xFFEF6C00),
  ('Rosado', 0xFFD63384),
  ('Morado', 0xFF6A3FA0),
  ('Café', 0xFF7A4E2D),
  ('Azul marino', 0xFF0E3E80),
  ('Negro', 0xFF1D1D1B),
];

/// El color del evento si se lee bien sobre blanco; si es muy claro
/// (amarillo, por ejemplo), el azul de la app.
Color colorLegible(Color c) => c.computeLuminance() > 0.3 ? Paleta.tinta : c;

/// Blanco u oscuro, según lo que se lea mejor sobre [fondo].
Color textoSobre(Color fondo) =>
    fondo.computeLuminance() > 0.45 ? const Color(0xFF14181F) : Colors.white;

/// Imagen propia del evento (escudo, logo del motivo). Vacío si no tiene.
class ImagenEvento extends StatelessWidget {
  final Evento evento;
  final double alto;
  const ImagenEvento({super.key, required this.evento, this.alto = 48});

  @override
  Widget build(BuildContext context) {
    final a = Almacen.i;
    Widget vacio(BuildContext _, Object __, StackTrace? ___) =>
        const SizedBox.shrink();
    final asset = a.assetImagen(evento);
    if (asset != null) {
      return Image.asset(asset,
          height: alto, fit: BoxFit.contain, errorBuilder: vacio);
    }
    final f = a.archivoImagen(evento);
    if (f != null) {
      return Image.file(f, height: alto, fit: BoxFit.contain, errorBuilder: vacio);
    }
    return const SizedBox.shrink();
  }
}

/// Franja con los dos colores del evento.
class FranjaColores extends StatelessWidget {
  final Evento evento;
  final double alto;
  const FranjaColores({super.key, required this.evento, this.alto = 8});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: alto,
        child: Row(
          children: [
            Expanded(flex: 3, child: ColoredBox(color: Color(evento.color1))),
            Expanded(flex: 1, child: ColoredBox(color: Color(evento.color2))),
          ],
        ),
      );
}

/// Encabezado compacto del evento: colores, nombre, fecha, imagen y escudo.
class BandaEvento extends StatelessWidget {
  final Evento evento;
  const BandaEvento({super.key, required this.evento});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FranjaColores(evento: evento),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        evento.nombre,
                        style: TextStyle(
                          fontFamily: 'BarlowCondensed',
                          fontWeight: FontWeight.w700,
                          fontSize: 22,
                          height: 1.1,
                          color: colorLegible(Color(evento.color1)),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(fechaLarga(evento.fecha),
                          style: const TextStyle(color: Paleta.pizarra)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ImagenEvento(evento: evento, alto: 46),
                const SizedBox(width: 6),
                const EscudoEscuela(tamano: 42),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
