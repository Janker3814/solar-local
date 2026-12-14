import 'package:material_ui/material_ui.dart';

enum EnergyAccent {
  solar(Color(0xff925500), Color(0xffffca71)),
  grid(Color(0xff7146a1), Color(0xffc7adff)),
  home(Color(0xff006385), Color(0xff83cfff)),
  battery(Color(0xff176749), Color(0xff75e2ad)),
  wallbox(Color(0xff00716b), Color(0xff77e1d3));

  const EnergyAccent(this.light, this.dark);
  final Color light;
  final Color dark;

  Color of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
