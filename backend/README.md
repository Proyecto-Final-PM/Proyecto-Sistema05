# Backend - Sistema de Recolección de Reciclables

## 1. Descripción

El backend proporciona una API REST para gestionar las operaciones del Sistema de Recolección de Reciclables y centralizar el acceso a la base de datos MySQL.

Sus principales funcionalidades son:

- Registro e inicio de sesión de usuarios.
- Autenticación mediante JWT.
- Autorización según los roles usuario y operador.
- Administración de categorías de materiales reciclables.
- Creación, consulta, modificación y cancelación de solicitudes.
- Actualización del estado de las solicitudes.
- Registro de cantidades recolectadas.
- Consulta del historial de operaciones.
- Almacenamiento y consulta de evidencias fotográficas.
- Verificación de disponibilidad del servidor y de la base de datos.
- Administración de conexiones y manejo centralizado de errores.

## 2. Tecnologías utilizadas

| Tecnología | Función |
|---|---|
| Node.js 24 | Entorno de ejecución |
| Express 5 | Desarrollo de la API REST |
| MySQL 8 | Base de datos relacional |
| mysql2 | Conexión y administración del pool de MySQL |
| bcryptjs | Generación y verificación de hashes de contraseñas |
| jsonwebtoken | Generación y validación de tokens JWT |
| express-validator | Validación de datos |
| multer | Recepción de evidencias fotográficas |
| dotenv | Configuración mediante variables de entorno |
| cors | Control de acceso desde orígenes web |

## 3. Requisitos previos

Para ejecutar el backend se requiere:

- Node.js 24.
- npm.
- MySQL Server 8.
- Cliente de MySQL o MySQL Workbench.
- Git.
- Postman, opcional para realizar pruebas de la API.

No es necesario instalar XAMPP ni Docker.

Para comprobar la instalación de Node.js y npm:

```bash
node --version
npm --version
```

## 4. Estructura del backend

```text
backend/
├── scripts/
│   └── generar-token.js
├── src/
│   ├── config/
│   │   └── db.js
│   ├── controllers/
│   ├── middlewares/
│   ├── routes/
│   ├── services/
│   ├── utils/
│   │   ├── dbErrors.js
│   │   └── logger.js
│   └── app.js
├── uploads/
├── .env.example
├── package.json
├── package-lock.json
├── server.js
└── README.md
```

| Directorio o archivo | Responsabilidad |
|---|---|
| config | Configuración de la conexión con MySQL |
| controllers | Procesamiento de peticiones y respuestas HTTP |
| middlewares | Autenticación, autorización, carga de archivos y errores |
| routes | Definición de endpoints |
| services | Lógica de negocio y operaciones con la base de datos |
| utils | Utilidades para identificar errores y generar registros seguros |
| scripts | Herramientas auxiliares de desarrollo |
| uploads | Almacenamiento local de evidencias fotográficas |
| app.js | Configuración de Express y registro de rutas |
| server.js | Inicialización del servidor HTTP |

## 5. Instalación de dependencias

Desde la raíz del repositorio:

```bash
cd backend
npm ci
```

El comando instala las dependencias utilizando las versiones registradas en package-lock.json.

No se debe incluir node_modules en el repositorio.

## 6. Inicialización de la base de datos

Los scripts SQL se encuentran en el directorio database de la raíz del proyecto:

- schema.sql: creación de la base de datos, tablas, relaciones y restricciones.
- seed.sql: inserción de usuarios, categorías y solicitudes de prueba.

### 6.1. Iniciar MySQL

En Windows, verificar que el servicio de MySQL se encuentre activo.

Desde PowerShell:

```powershell
Get-Service MySQL80
```

Si el servicio está detenido, abrir PowerShell como administrador y ejecutar:

```powershell
Start-Service MySQL80
```

El nombre del servicio puede variar dependiendo de la instalación.

### 6.2. Acceder a MySQL

```bash
mysql -u root -p
```

Introducir la contraseña correspondiente a la instalación local.

Si el comando mysql no está disponible, utilizar MySQL Workbench o agregar el directorio bin de MySQL a la variable PATH.

### 6.3. Ejecutar los scripts

Desde el cliente de MySQL, ejecutar primero schema.sql y después seed.sql:

```sql
SOURCE D:/ruta/Proyecto-Sistema05/database/schema.sql;
SOURCE D:/ruta/Proyecto-Sistema05/database/seed.sql;
```

Reemplazar las rutas por la ubicación real del repositorio.

También es posible abrir y ejecutar ambos archivos desde MySQL Workbench, respetando el mismo orden.

### 6.4. Verificar la base de datos

```sql
USE recoleccion_reciclables;

SHOW TABLES;
```

Se deben encontrar las siguientes cinco tablas:

| Tabla | Descripción |
|---|---|
| usuarios | Cuentas, hashes de contraseñas y roles |
| categorias | Clasificación de materiales reciclables |
| solicitudes | Información, ubicación y estado de las solicitudes |
| evidencias | Metadatos de fotografías |
| historial | Registro de acciones realizadas sobre las solicitudes |

Para consultar los datos iniciales:

```sql
SELECT id, nombre, correo, rol FROM usuarios;

SELECT id, nombre FROM categorias;

SELECT id, usuario_id, categoria_id, estado, cancelada
FROM solicitudes;
```

En una base de datos recién inicializada, se esperan dos usuarios, cuatro categorías y cuatro solicitudes de prueba.

### 6.5. Consideraciones sobre los scripts

El archivo schema.sql utiliza CREATE IF NOT EXISTS para crear la base de datos y las tablas sin eliminar los registros existentes.

El archivo seed.sql incorpora mecanismos para evitar duplicados en los datos iniciales.

Sin embargo, ejecutar nuevamente seed.sql actualiza los nombres, roles y hashes de contraseña de las cuentas de prueba. Por lo tanto, puede restablecer las contraseñas que hayan sido modificadas localmente.

No ejecutar los datos de prueba sobre una base de datos de producción.

## 7. Configuración de variables de entorno

Desde el directorio backend, crear una copia de .env.example.

En PowerShell:

```powershell
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
}
```

Si el archivo .env ya existe, conservarlo y agregar únicamente las variables faltantes.

Configurar el archivo con los valores correspondientes al entorno local:

```env
# Servidor
PORT=3000
NODE_ENV=development

# Origenes autorizados
CORS_ORIGIN=http://localhost:8080,http://localhost:8081

# Base de datos
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=CONTRASENA_LOCAL
DB_NAME=recoleccion_reciclables

# Pool de conexiones
DB_CONNECTION_LIMIT=10
DB_QUEUE_LIMIT=50
DB_CONNECT_TIMEOUT=5000
DB_MAX_IDLE=5
DB_IDLE_TIMEOUT=60000

# Autenticacion
JWT_SECRET=CLAVE_SECRETA_SEGURA
JWT_EXPIRES_IN=1d

# Almacenamiento de evidencias
UPLOADS_DIR=uploads
```

Los valores CONTRASENA_LOCAL y CLAVE_SECRETA_SEGURA son marcadores de ejemplo y deben reemplazarse.

Para generar una clave JWT aleatoria se puede ejecutar:

```bash
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

Copiar el resultado en JWT_SECRET y mantenerlo privado.

### 7.1. Variables de configuración general

| Variable | Descripción |
|---|---|
| PORT | Puerto HTTP del backend |
| NODE_ENV | Entorno de ejecución |
| CORS_ORIGIN | Orígenes web autorizados, separados por comas |
| DB_HOST | Dirección del servidor MySQL |
| DB_PORT | Puerto de MySQL |
| DB_USER | Usuario de MySQL |
| DB_PASSWORD | Contraseña de MySQL |
| DB_NAME | Nombre de la base de datos |
| JWT_SECRET | Clave utilizada para firmar y validar tokens |
| JWT_EXPIRES_IN | Tiempo de vigencia de los tokens |
| UPLOADS_DIR | Directorio de almacenamiento de evidencias |

Las rutas relativas de UPLOADS_DIR se resuelven desde el directorio backend.

El archivo .env contiene información privada y no debe subirse a GitHub.

## 8. Administración del pool de conexiones

La conexión con MySQL se encuentra centralizada en src/config/db.js mediante un pool de mysql2.

El pool permite reutilizar conexiones, limitar el número de conexiones simultáneas y controlar la acumulación de operaciones pendientes.

### 8.1. Parámetros configurables

| Variable | Valor predeterminado | Descripción |
|---|---:|---|
| DB_CONNECTION_LIMIT | 10 | Máximo de conexiones simultáneas |
| DB_QUEUE_LIMIT | 50 | Máximo de peticiones en espera de una conexión |
| DB_CONNECT_TIMEOUT | 5000 | Tiempo máximo para establecer una conexión, en milisegundos |
| DB_MAX_IDLE | 5 | Máximo de conexiones inactivas conservadas |
| DB_IDLE_TIMEOUT | 60000 | Tiempo de inactividad para liberar conexiones, en milisegundos |

Los parámetros numéricos se validan antes de configurar el pool. Si un valor es inválido o se encuentra fuera del intervalo permitido, se utiliza su valor predeterminado.

El número máximo de conexiones inactivas no puede superar el límite total de conexiones.

### 8.2. Parámetros adicionales

- waitForConnections: permite esperar cuando todas las conexiones están ocupadas.
- enableKeepAlive: habilita TCP keepalive.
- keepAliveInitialDelay: establece el retraso inicial de TCP keepalive.

El tiempo DB_CONNECT_TIMEOUT corresponde al establecimiento de una conexión. No representa un límite para la duración de las consultas SQL ni para el tiempo de espera en la cola.

Los valores predeterminados son una configuración inicial para el proyecto y pueden ajustarse según las necesidades del entorno.

### 8.3. Liberación de conexiones

Las operaciones que requieren transacciones obtienen una conexión mediante getConnection().

Cuando ocurre un error, se intenta revertir la transacción mediante rollback().

Las conexiones se liberan mediante release() dentro de bloques finally, permitiendo su reutilización por otras operaciones.

### 8.4. Recuperación de conexiones

Cuando MySQL no se encuentra disponible, las operaciones dependientes de la base de datos pueden responder con HTTP 503.

El pool permite establecer nuevas conexiones cuando MySQL vuelve a estar disponible, sin requerir un reinicio manual del backend en condiciones normales.

No se reenvían automáticamente operaciones de escritura fallidas, ya que esto podría generar operaciones duplicadas.

## 9. Ejecución del backend

Desde el directorio backend:

### Modo normal

```bash
npm start
```

### Modo desarrollo

```bash
npm run dev
```

El modo desarrollo utiliza node --watch para reiniciar el servidor cuando se modifican archivos del código.

El servidor escucha en 0.0.0.0 y utiliza el puerto configurado en PORT.

Salida esperada:

```text
Servidor escuchando en 0.0.0.0:3000
Acceso local: http://localhost:3000
```

URL base de la API:

```text
http://localhost:3000/api
```

## 10. Usuarios y datos de prueba

El archivo seed.sql crea las siguientes cuentas:

| Correo | Nombre | Rol |
|---|---|---|
| usuario.prueba@example.com | Usuario | usuario |
| operador.prueba@example.com | Operador | operador |

Las contraseñas se almacenan mediante hashes bcrypt.

Solicitar al equipo las contraseñas de desarrollo correspondientes a estas cuentas. Si no están disponibles, establecer nuevas contraseñas de prueba de forma controlada en la base de datos local.

El registro público únicamente permite crear cuentas con rol usuario.

### 10.1. Categorías iniciales

- Plástico.
- Papel.
- Vidrio.
- Metal.

### 10.2. Solicitudes iniciales

| Categoría | Estado |
|---|---|
| Plástico | solicitada |
| Papel | aceptada |
| Vidrio | en_recoleccion |
| Metal | finalizada |

La solicitud finalizada contiene una cantidad recolectada de 12.50 kg.

### 10.3. Generación de tokens auxiliares

El archivo scripts/generar-token.js permite generar tokens auxiliares para pruebas de autenticación durante el desarrollo.

```bash
node scripts/generar-token.js
```

Los tokens generados deben tratarse como credenciales privadas.

Este script no forma parte del inicio normal del servidor y no debe utilizarse en producción. Los tokens generados no deben incluirse en capturas de pantalla, documentación ni archivos del repositorio.

Para las pruebas funcionales se recomienda obtener el token mediante POST /api/auth/login.

## 11. Verificación del funcionamiento

Las siguientes peticiones pueden realizarse mediante Postman.

### 11.1. Estado general del servidor

Método: GET

URL:

```text
http://localhost:3000/api/health
```

Autenticación: no requerida.

Respuesta esperada: 200 OK.

```json
{
    "status": "ok",
    "message": "API de Recolección de Reciclables funcionando"
}
```

### 11.2. Estado de la base de datos

Método: GET

URL:

```text
http://localhost:3000/api/health/db
```

Autenticación: no requerida.

Respuesta esperada: 200 OK.

```json
{
    "status": "ok",
    "message": "Conexión con la base de datos establecida correctamente"
}
```

### 11.3. Inicio de sesión

Método: POST

URL:

```text
http://localhost:3000/api/auth/login
```

Body JSON:

```json
{
    "correo": "usuario.prueba@example.com",
    "password": "CONTRASENA_DE_PRUEBA"
}
```

Reemplazar la contraseña por la correspondiente a la cuenta local.

Respuesta esperada: 200 OK, con los datos del usuario y un token JWT.

### 11.4. Consultar el usuario autenticado

Método: GET

URL:

```text
http://localhost:3000/api/auth/me
```

Encabezado:

```http
Authorization: Bearer TOKEN_JWT
```

Respuesta esperada: 200 OK, con el identificador, nombre, correo y rol del usuario.

### 11.5. Consultar categorías y solicitudes

Utilizando el token obtenido durante el inicio de sesión:

```http
GET /api/categorias
GET /api/solicitudes
```

Ambas peticiones deben devolver HTTP 200 cuando MySQL se encuentre disponible y el token sea válido.

## 12. Endpoints de la API

| Método | Ruta | Acceso |
|---|---|---|
| GET | /api/health | Público |
| GET | /api/health/db | Público |
| POST | /api/auth/registro | Público |
| POST | /api/auth/login | Público |
| GET | /api/auth/me | Autenticado |
| GET | /api/categorias | Autenticado |
| GET | /api/categorias/:id | Autenticado |
| POST | /api/categorias | Operador |
| PUT | /api/categorias/:id | Operador |
| POST | /api/solicitudes | Usuario |
| GET | /api/solicitudes | Autenticado |
| GET | /api/solicitudes/:id | Propietario u operador |
| PUT | /api/solicitudes/:id | Propietario |
| PATCH | /api/solicitudes/:id/cancelar | Propietario |
| PATCH | /api/solicitudes/:id/estado | Operador |
| GET | /api/solicitudes/:id/historial | Propietario u operador |
| POST | /api/solicitudes/:id/evidencias | Propietario u operador |
| GET | /api/solicitudes/:id/evidencias | Propietario u operador |
| GET | /api/evidencias/:id/archivo | Propietario u operador |

Las operaciones están sujetas a las validaciones, permisos y reglas de negocio correspondientes.

Consultar el [contrato de la API](../docs/api-contract.md) para conocer las estructuras JSON, parámetros, respuestas y restricciones de cada endpoint.

## 13. Acceso desde diferentes dispositivos

La URL base depende de la plataforma utilizada por Flutter.

| Plataforma | URL base |
|---|---|
| Flutter Web | http://localhost:3000/api |
| Windows | http://localhost:3000/api |
| Emulador Android | http://10.0.2.2:3000/api |
| Dispositivo físico | http://IP_DE_LA_PC:3000/api |

Para acceder desde un dispositivo físico:

1. Conectar la computadora y el dispositivo a la misma red local de confianza.
2. Ejecutar ipconfig en la computadora.
3. Identificar la dirección IPv4 del adaptador activo.
4. Iniciar el backend.
5. Permitir el acceso al puerto del backend en el firewall de la red privada, si es necesario.
6. Configurar la URL base de Flutter utilizando la dirección IPv4 obtenida.

Desde el directorio `frontend`, ejecutar:

Ejemplo:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.100:3000/api
```

Reemplazar la dirección IP por la correspondiente al equipo que ejecuta el backend.

### 13.1. Configuración de CORS

Los orígenes web permitidos se configuran mediante CORS_ORIGIN.

```env
CORS_ORIGIN=http://localhost:8080,http://localhost:8081
```

Cada origen debe coincidir con el esquema, host y puerto desde el cual se ejecuta Flutter Web.

Después de modificar esta variable, reiniciar el backend.

Los clientes nativos y Postman pueden realizar peticiones sin encabezado Origin.

CORS no sustituye la autenticación ni la autorización mediante JWT.

## 14. Almacenamiento de evidencias

Las fotografías se reciben mediante multipart/form-data utilizando el campo imagen.

Características:

- Una fotografía por petición.
- Tamaño máximo de 5 MB.
- Formatos JPEG, PNG y WebP.
- Validación mediante firmas binarias.
- Nombres únicos generados mediante UUID.
- Almacenamiento local configurable.
- Registro de metadatos en MySQL.
- Acceso protegido mediante JWT y permisos sobre la solicitud.

El directorio predeterminado es backend/uploads.

Las fotografías no deben incluirse en GitHub.

Si se modifica UPLOADS_DIR, se debe excluir también el nuevo directorio del control de versiones.

## 15. Manejo de errores HTTP

El backend utiliza un middleware centralizado para gestionar errores.

| Código | Descripción |
|---|---|
| 200 | Operación exitosa |
| 201 | Recurso creado |
| 400 | Datos inválidos |
| 401 | Token ausente, inválido o vencido |
| 403 | Permisos insuficientes |
| 404 | Recurso no encontrado |
| 409 | Conflicto con el estado del recurso |
| 413 | Archivo demasiado grande |
| 500 | Error interno del servidor |
| 503 | Servicio temporalmente no disponible |

Los errores generales utilizan la siguiente estructura:

```json
{
    "error": "Descripción del error"
}
```

Cuando se identifica un error de conexión con MySQL o saturación del pool, el middleware responde con HTTP 503:

```json
{
    "error": "El servicio de base de datos no está disponible temporalmente"
}
```

El endpoint /api/health/db conserva su estructura específica:

```json
{
    "status": "error",
    "message": "No fue posible conectar con la base de datos"
}
```

Los errores internos inesperados devuelven HTTP 500 sin exponer detalles técnicos al cliente.

## 16. Seguridad de los registros

La utilidad src/utils/logger.js centraliza los registros de errores y advertencias.

Los registros utilizan mensajes fijos con fecha, hora, nivel y contexto general.

Ejemplo:

```text
[2026-11-30T22:50:00.000Z] [ERROR] MySQL: no fue posible verificar la conexión.
```

Los registros de errores revisados evitan imprimir:

- Contraseñas.
- Tokens JWT.
- Claves secretas.
- Consultas SQL completas.
- Parámetros de consultas.
- Objetos completos de errores.
- Rutas internas de almacenamiento de evidencias.

No se deben enviar datos proporcionados por usuarios ni objetos de error directamente a las funciones del logger.

Los archivos .env y las fotografías deben mantenerse fuera del repositorio.

## 17. Pruebas de indisponibilidad y recuperación de MySQL

Estas pruebas deben realizarse únicamente en un entorno local de desarrollo.

### 17.1. Funcionamiento normal

1. Iniciar MySQL.
2. Iniciar el backend mediante npm start.
3. Consultar GET /api/health.
4. Consultar GET /api/health/db.
5. Iniciar sesión y consultar categorías y solicitudes.

Resultado esperado: las operaciones responden correctamente.

### 17.2. Simular una caída de MySQL

Sin detener el backend, abrir PowerShell como administrador y ejecutar:

```powershell
Stop-Service MySQL80
```

Comprobar el estado:

```powershell
Get-Service MySQL80
```

El servicio debe aparecer como Stopped.

Realizar las siguientes peticiones:

| Petición | Resultado esperado |
|---|---|
| GET /api/health | 200 OK |
| GET /api/health/db | 503 Service Unavailable |
| GET /api/categorias con token válido | 503 Service Unavailable |
| GET /api/solicitudes con token válido | 503 Service Unavailable |
| POST /api/auth/login con datos válidos | 503 Service Unavailable |

Verificar que el proceso del backend permanezca activo y que los registros no expongan información sensible.

### 17.3. Restablecer MySQL

Sin reiniciar el backend, ejecutar:

```powershell
Start-Service MySQL80
```

Verificar:

```powershell
Get-Service MySQL80
```

Cuando MySQL esté disponible, repetir las peticiones anteriores.

Resultado esperado:

- GET /api/health devuelve 200.
- GET /api/health/db devuelve 200.
- Las consultas de categorías y solicitudes vuelven a funcionar.
- El inicio de sesión funciona nuevamente.
- No es necesario reiniciar manualmente el backend.

## 18. Solución de problemas frecuentes

| Problema | Posible causa o solución |
|---|---|
| ECONNREFUSED | Verificar que MySQL esté iniciado y que DB_HOST y DB_PORT sean correctos |
| Error 503 | Comprobar la disponibilidad de MySQL y la configuración del pool |
| Error 401 | Obtener un token válido mediante el inicio de sesión |
| Error 403 | Verificar el rol y los permisos del usuario |
| Error 409 | Revisar las restricciones y el estado actual del recurso |
| Error 500 | Revisar la configuración y los registros seguros del backend |
| EADDRINUSE | El puerto del backend está ocupado |
| Error de acceso a MySQL | Revisar DB_USER y DB_PASSWORD |
| Base de datos inexistente | Ejecutar schema.sql |
| No existen categorías o usuarios de prueba | Ejecutar seed.sql en desarrollo |
| Error de CORS | Verificar que el origen web esté autorizado |
| Sin acceso desde el celular | Revisar la dirección IPv4, la red local y el firewall |

Para verificar el puerto del backend en Windows:

```powershell
netstat -ano | findstr :3000
```

Para verificar el servicio de MySQL:

```powershell
Get-Service MySQL80
```

## 19. Consideraciones para producción

La configuración descrita corresponde al entorno de desarrollo.

Para un despliegue en producción se debe considerar:

- Utilizar HTTPS.
- Configurar NODE_ENV=production.
- Utilizar un usuario de MySQL con permisos limitados.
- No utilizar cuentas ni contraseñas de prueba.
- Mantener las claves y contraseñas fuera del repositorio.
- Autorizar únicamente los orígenes web necesarios.
- Utilizar almacenamiento persistente para las evidencias.
- Realizar respaldos de la base de datos y de las fotografías.
- Ajustar los límites del pool según los recursos disponibles.

Las rutas auxiliares de prueba no se habilitan cuando NODE_ENV es production.

## 20. Documentación relacionada

- [README general del proyecto](../README.md)
- [Contrato de la API REST](../docs/api-contract.md)
- [Esquema de la base de datos](../database/schema.sql)
- [Datos iniciales de prueba](../database/seed.sql)
- [Configuración de ejemplo](.env.example)