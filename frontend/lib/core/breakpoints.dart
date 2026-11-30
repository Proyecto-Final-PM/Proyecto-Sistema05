class Breakpoints {
  Breakpoints._();

  static const double movilMaximo = 600;
  static const double escritorioMinimo = 1024;
  static const double anchoMaximoContenido = 1100;

  static bool esCelular(double ancho) => ancho < movilMaximo;

  static bool esTableta(double ancho) =>
      ancho >= movilMaximo && ancho <= escritorioMinimo;

  static bool esEscritorio(double ancho) => ancho > escritorioMinimo;
}