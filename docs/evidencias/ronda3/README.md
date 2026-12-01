# Issue #66 - Pruebas de recursos móviles

## Información de las pruebas

- **Dispositivo:** Samsung Galaxy A15 (SM-A155M).
- **Sistema operativo:** Android 16.
- **Entorno:** Aplicación Flutter ejecutada en dispositivo físico.
- **Fecha:** 30 de noviembre / 1 de diciembre de 2026.

## Resultados de las pruebas

### 1. Cámara
- **Estado:** Aprobada.
- Se comprobó que la aplicación permite abrir la cámara y tomar fotografías correctamente.
- La imagen capturada se visualizó en el formulario.

### 2. Galería
- **Estado:** Aprobada.
- Se comprobó que es posible seleccionar imágenes desde la galería del dispositivo.
- La imagen seleccionada se visualizó correctamente.

### 3. Permisos de ubicación
- **Estado:** Aprobada.
- Al denegar el permiso, la aplicación detectó que no tenía autorización y dirigió al usuario a los ajustes del sistema.
- Después de conceder el permiso, fue posible obtener las coordenadas.
- Se observó que el mensaje informativo previo a la redirección desaparece rápidamente.

### 4. GPS
- **Estado:** Aprobada.
- Con el GPS desactivado, la aplicación solicitó activarlo.
- Al encenderlo, se obtuvo correctamente la latitud y longitud.

### 5. Registro de solicitud
- **Estado:** Aprobada.
- Se registró una solicitud con fotografía y ubicación.
- Se comprobó que el guardado se realizó correctamente.

## Evidencias

- `FuncionamientoCamara.mp4`: prueba de captura mediante cámara.
- `FuncionamientoGaleria.mp4`: prueba de selección desde galería.
- `PruebaCamara.jpeg`: fotografía de prueba.
- `QuitarPermisosUbicacion.mp4`: prueba relacionada con permisos de ubicación.
- `GuardadoCorrecto.png`: evidencia del guardado correcto.
- `SolicitudCompleta.mp4`: registro de una solicitud completa.

## Observaciones

- El permiso de cámara no apareció como permiso independiente en los ajustes de la aplicación.
- Al denegar el permiso de ubicación, la aplicación redirigió a los ajustes del sistema.
- El mensaje informativo previo a la redirección se mostró durante poco tiempo.
- No se reportaron fallos funcionales durante las pruebas realizadas.

## Conclusión

Las pruebas de cámara, galería, permisos de ubicación, GPS y registro de solicitudes se realizaron satisfactoriamente en un dispositivo Android físico.
