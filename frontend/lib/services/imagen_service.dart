import 'package:image_picker/image_picker.dart';

class ImagenService {
  final ImagePicker _picker = ImagePicker();

  /// Permite tomar una fotografía con la cámara.
  Future<XFile?> tomarFotografia() async {
    try {
      return await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } catch (e) {
      throw Exception('No se pudo acceder a la cámara: $e');
    }
  }

  /// Permite seleccionar una fotografía de la galería o archivos.
  Future<XFile?> seleccionarGaleria() async {
    try {
      return await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } catch (e) {
      throw Exception('No se pudo seleccionar la imagen: $e');
    }
  }
}
