# Documentación técnica del frontend

## 1. Descripción general

El frontend de **Sistema de Recolección de Reciclables** está desarrollado con Flutter y Dart. Consume la API REST del backend mediante HTTP y utiliza JSON para intercambiar información.

La aplicación contempla los roles de usuario y operador. La interfaz adapta su distribución al tamaño de pantalla y ofrece funcionalidades de autenticación, solicitudes, consulta de detalles, historial, evidencias y perfil.

## 2. Organización del código

El código principal se encuentra en `frontend/lib/`:

| Directorio o archivo | Responsabilidad |
|---|---|
| `core/` | Configuración de API, rutas, tema y puntos de adaptación. |
| `models/` | Modelos de usuario, solicitud, categoría, historial, evidencia y enumeraciones. |
| `providers/` | Estado de autenticación, solicitudes, tema y preferencia de sacudida. |
| `services/` | Comunicación con la API, caché, conectividad, imágenes, ubicación y detección de sacudida. |
| `screens/` | Pantallas de autenticación, principal, listado, detalle, formulario, perfil y operador. |
| `widgets/` | Componentes reutilizables de interfaz. |

La gestión de estado se apoya en Provider. La configuración de la dirección base de la API se centraliza en `core/api_config.dart`.

## 3. Configuración de la API

La aplicación permite definir la dirección de la API mediante la variable de compilación `API_BASE_URL`.

Si no se proporciona, se utilizan valores predeterminados según la plataforma:
- Web y escritorio: `http://localhost:3000/api`.
- Emulador Android: `http://10.0.2.2:3000/api`.
- iOS: `http://localhost:3000/api`.

En un teléfono físico, `localhost` se refiere al propio dispositivo. Para probar contra un backend local, se debe utilizar la dirección IP de la computadora en la red Wi-Fi y asegurarse de que ambos dispositivos puedan comunicarse.

La dirección de producción usada para la compilación de entrega es:

`https://proyecto-sistema05-production.up.railway.app/api`

## 4. Sesión y autenticación

El estado de autenticación se administra mediante `AuthProvider` y los servicios de autenticación y API.

La aplicación conserva información de sesión local mediante SharedPreferences, comprueba la vigencia del token y contempla la restauración de una sesión local cuando no hay conexión. Al cerrar sesión se limpia el estado asociado a la cuenta.

Las solicitudes HTTP utilizan el token de autenticación cuando corresponde. Los errores de autorización, como una respuesta 401, se gestionan como una sesión que requiere cerrarse o renovarse.

## 5. Caché y funcionamiento sin conexión

La caché local utiliza SharedPreferences y se separa por usuario y rol con el prefijo:

`cache:v1:user:<id>:<rol>:`

Se pueden almacenar respuestas de:
- Categorías.
- Listados de solicitudes, diferenciados por sus parámetros de consulta.
- Detalle de una solicitud.
- Historial.
- Metadatos de evidencias.

Cada entrada conserva la fecha de actualización. Antes de utilizar los datos, el servicio valida su estructura y su correspondencia con la sesión actual.

El proveedor distingue entre información obtenida de la caché, consultas sin conexión y ausencia de datos disponibles en caché. Cuando se recupera la conectividad, vuelve a consultar los recursos afectados; para los listados conserva los filtros aplicados.

Las modificaciones de solicitudes invalidan los listados y, cuando corresponde, el detalle, historial y evidencias relacionados. Al finalizar la sesión se elimina la caché correspondiente al usuario.

La caché permite consultar información previamente guardada; no convierte las operaciones de escritura en operaciones sin conexión. Las escrituras requieren conectividad con el servidor. Si el resultado de una escritura queda incierto por un error de conexión, se debe verificar el estado en el servidor antes de repetirla.

El servicio de conectividad distingue entre disponibilidad de red y acceso efectivo al servidor. Cuando se registra un fallo, intenta recuperar los recursos afectados y realiza reintentos periódicos cada 15 segundos mientras haya red disponible.

## 6. Recursos del dispositivo

### 6.1 Imágenes y evidencias

`ImagenService` permite tomar una fotografía con la cámara o seleccionar una imagen de la galería. La selección solicita calidad 85 y limita las dimensiones máximas a 1600 píxeles.

La disponibilidad de cámara o galería depende de la plataforma, los permisos y las capacidades del dispositivo.

### 6.2 Ubicación

`UbicacionService` utiliza Geolocator para consultar la ubicación. Comprueba el estado del servicio de ubicación y gestiona permisos concedidos, denegados o bloqueados. El acceso depende de la configuración y permisos del sistema operativo.

### 6.3 Actualización por sacudida

La preferencia **Sacudir para actualizar** se guarda localmente y está desactivada por defecto. El detector utiliza un umbral de aceleración de `15.0` y un periodo de enfriamiento de un segundo. No se habilita en Web y está limitado a Android e iOS.

## 7. Preparación del entorno de desarrollo

Desde el directorio `frontend`, instalar las dependencias:

```powershell
flutter pub get
```

Para ejecutar la aplicación localmente, se debe indicar el dispositivo de destino y la dirección de la API. Ejemplos:

```powershell
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://localhost:3000/api
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000/api
flutter run -d <ID_DISPOSITIVO> --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

El último ejemplo corresponde al emulador Android. Para un dispositivo físico, sustituir la dirección por la IP accesible de la computadora donde se ejecuta el backend.

## 8. Compilaciones

### Android (APK de lanzamiento)

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

### Web (lanzamiento)

```powershell
flutter build web --release --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

La compilación web se genera en `frontend/build/web/`. El APK de lanzamiento se genera en `frontend/build/app/outputs/flutter-apk/`.

## 9. Pruebas y validación

Desde `frontend`, ejecutar:

```powershell
flutter analyze
flutter test
```

`flutter analyze` revisa errores, advertencias y avisos estáticos. `flutter test` ejecuta las pruebas automatizadas del frontend.

En la validación registrada para esta documentación, `flutter analyze` finalizó con una advertencia por la declaración `_RutaConDuracion` sin uso y avisos de miembros deprecados de Flutter, incluidos algunos usos en pruebas. Estos resultados deben revisarse al actualizar el SDK o antes de una entrega.

Las pruebas automatizadas complementan la verificación manual en las plataformas objetivo. Para validar funciones que dependen de cámara, ubicación, sensores o conectividad real, realizar pruebas en el dispositivo correspondiente.

## 10. Documentación relacionada

- README principal: descripción general, configuración del proyecto y ejecución.
- Contrato de API: rutas y formato de intercambio con el backend.
- Esquema de base de datos: estructura de la base de datos.
- Datos iniciales: datos de preparación de la base de datos.
