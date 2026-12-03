
# Backend - Sistema de Recolección de Reciclables

## 1. Descripción

El backend proporciona una API REST desarrollada con Node.js y Express para gestionar las operaciones del Sistema de Recolección de Reciclables.

Su función principal es centralizar la información utilizada por las aplicaciones Flutter en Android, Web y Windows, garantizando que las operaciones se realicen conforme a las reglas de negocio, permisos y validaciones establecidos.

El backend se encuentra desplegado en Railway y utiliza una base de datos MySQL centralizada y almacenamiento persistente para las evidencias fotográficas.

### Funcionalidades principales

- Registro e inicio de sesión de usuarios.
- Autenticación mediante JWT.
- Autorización por roles y propiedad de recursos.
- Administración de categorías de materiales reciclables.
- Creación, consulta, modificación y cancelación de solicitudes.
- Búsqueda y filtrado de solicitudes.
- Actualización del estado de las solicitudes.
- Registro de cantidades recolectadas.
- Consulta del historial de operaciones.
- Almacenamiento y consulta de evidencias fotográficas.
- Verificación de disponibilidad del servidor y MySQL.
- Manejo centralizado de errores.
- Administración y recuperación de conexiones con MySQL.
- Limitación de peticiones y protección de endpoints.

## 2. Acceso a la API

### Entorno de producción

URL pública del servidor:

https://proyecto-sistema05-production.up.railway.app

URL base de la API REST:

https://proyecto-sistema05-production.up.railway.app/api

Endpoints públicos de verificación:

- https://proyecto-sistema05-production.up.railway.app/api/health
- https://proyecto-sistema05-production.up.railway.app/api/health/db

Aplicación Flutter Web:

https://proyecto-sistema05.onrender.com

### Entorno de desarrollo

URL base predeterminada:

```text
http://localhost:3000/api
```

La dirección puede variar según el puerto configurado y el dispositivo utilizado.

Las rutas documentadas incluyen el prefijo /api. Este prefijo no debe duplicarse al construir las peticiones.

## 3. Tecnologías utilizadas

| Tecnología | Función |
|---|---|
| Node.js 24 | Entorno de ejecución |
| Express 5 | Desarrollo de la API REST |
| MySQL 8 | Base de datos relacional |
| mysql2 | Administración de conexiones con MySQL |
| bcryptjs | Generación y verificación de hashes de contraseñas |
| jsonwebtoken | Generación y validación de tokens JWT |
| express-validator | Validación de datos recibidos |
| Multer | Recepción de evidencias fotográficas |
| dotenv | Configuración mediante variables de entorno |
| CORS | Control de acceso desde orígenes web |
| Helmet | Encabezados HTTP de seguridad |
| express-rate-limit | Limitación de peticiones |
| Railway | Infraestructura de producción |
| Git y GitHub | Control de versiones |
| Postman | Pruebas funcionales de la API |

Las versiones específicas de las dependencias se encuentran registradas en package.json y package-lock.json.

## 4. Arquitectura del backend

El backend utiliza una arquitectura organizada por capas, separando la recepción de peticiones HTTP, la validación de datos, la lógica de negocio y el acceso a los recursos de almacenamiento.

### 4.1. Arquitectura general

```mermaid
flowchart TD
    A[Flutter Android]
    B[Flutter Web - Render]
    C[Flutter Windows]

    A -->|HTTPS| D
    B -->|HTTPS| D
    C -->|HTTPS| D

    subgraph Railway
        D[Servidor Express]
        D --> E[Rutas]
        E --> F[Middlewares y validaciones]
        F --> G[Controladores]
        G --> H[Servicios]
        H --> I[Pool de conexiones mysql2]
        I --> J[(MySQL)]
        H --> K[Volumen de evidencias]
        J --> L[Volumen de MySQL]
    end
```

Los clientes Flutter no acceden directamente a MySQL ni al sistema de archivos del servidor.

Toda comunicación se realiza mediante la API REST.

### 4.2. Responsabilidades de las capas

| Capa | Responsabilidad |
|---|---|
| Rutas | Definir endpoints, métodos HTTP y middlewares asociados |
| Middlewares | Autenticar, autorizar, validar, limitar peticiones y gestionar archivos |
| Controladores | Procesar peticiones y construir respuestas HTTP |
| Servicios | Aplicar reglas de negocio y ejecutar operaciones de almacenamiento |
| Configuración | Administrar la conexión con MySQL |
| Utilidades | Clasificar errores y generar registros controlados |

### 4.3. Flujo de una petición

Una petición protegida sigue, de manera general, el siguiente proceso:

1. El cliente Flutter envía una petición HTTP a la API.
2. Express identifica la ruta y el método correspondiente.
3. Los middlewares verifican el token JWT, los permisos y las validaciones aplicables.
4. El controlador recibe los datos de la petición.
5. El servicio ejecuta las reglas de negocio.
6. Se consulta o modifica MySQL y, cuando corresponde, el almacenamiento de evidencias.
7. El controlador devuelve una respuesta HTTP.
8. Flutter procesa la respuesta y actualiza su interfaz.

Los middlewares específicos dependen del endpoint solicitado.

### 4.4. Manejo de errores

Cuando ocurre un error durante el procesamiento, este puede delegarse al middleware centralizado.

El middleware identifica errores de validación, archivos, disponibilidad de MySQL y errores internos.

Las respuestas inesperadas utilizan mensajes controlados para reducir la exposición de información interna.

## 5. Estructura del backend

```text
backend/
├── scripts/
│   └── generar-token.js
├── src/
│   ├── config/
│   │   └── db.js
│   ├── controllers/
│   │   ├── auth.controller.js
│   │   ├── categorias.controller.js
│   │   ├── evidencias.controller.js
│   │   └── solicitudes.controller.js
│   ├── middlewares/
│   │   ├── auth.js
│   │   ├── errorHandler.js
│   │   ├── rateLimit.js
│   │   ├── roles.js
│   │   └── upload.js
│   ├── routes/
│   │   ├── auth.routes.js
│   │   ├── categorias.routes.js
│   │   ├── evidencias.routes.js
│   │   ├── prueba.routes.js
│   │   └── solicitudes.routes.js
│   ├── services/
│   │   ├── auth.service.js
│   │   ├── categorias.service.js
│   │   ├── evidencias.service.js
│   │   ├── historial.service.js
│   │   └── solicitudes.service.js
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

### Archivos principales

- server.js: carga las variables de entorno, valida la configuración e inicia el servidor HTTP.
- src/app.js: configura Express, Helmet, CORS, rutas y manejo de errores.
- src/config/db.js: configura el pool de conexiones con MySQL.
- src/middlewares/auth.js: verifica los tokens JWT y la identidad vigente del usuario.
- src/middlewares/roles.js: restringe operaciones según los roles permitidos.
- src/middlewares/rateLimit.js: establece los límites de peticiones.
- src/middlewares/upload.js: administra y valida la recepción de fotografías.
- src/middlewares/errorHandler.js: centraliza el tratamiento de errores.
- src/utils/dbErrors.js: identifica errores relacionados con MySQL.
- src/utils/logger.js: genera registros de errores y advertencias.

## 6. Requisitos previos

Para ejecutar el backend localmente se requiere:

- Node.js 24.
- npm.
- MySQL Server 8.
- Cliente de MySQL o MySQL Workbench.
- Git.
- Postman, opcional.

No es necesario instalar Docker ni XAMPP.

Para verificar las herramientas instaladas:

```bash
node --version
npm --version
mysql --version
git --version
```

## 7. Instalación local

### 7.1. Clonar el repositorio

```bash
git clone https://github.com/Proyecto-Final-PM/Proyecto-Sistema05.git
cd Proyecto-Sistema05
```

### 7.2. Instalar las dependencias

```bash
cd backend
npm ci
```

El comando npm ci instala las dependencias utilizando las versiones registradas en package-lock.json.

No se debe incorporar node_modules al repositorio.

### 7.3. Verificar dependencias

```bash
npm audit --omit=dev
```

Este comando permite consultar vulnerabilidades conocidas en las dependencias de producción.

Su resultado no sustituye una auditoría integral de seguridad.

## 8. Inicialización de MySQL

Los scripts SQL se encuentran en el directorio database de la raíz del proyecto.

- schema.sql: creación de la base de datos, tablas, relaciones y restricciones.
- seed.sql: inserción de datos iniciales de desarrollo.

### 8.1. Iniciar MySQL

En Windows, verificar el estado del servicio desde PowerShell:

```powershell
Get-Service MySQL80
```

Si el servicio se encuentra detenido, ejecutar PowerShell como administrador:

```powershell
Start-Service MySQL80
```

El nombre del servicio puede variar según la instalación.

### 8.2. Acceder a MySQL

```bash
mysql -u root -p
```

Introducir la contraseña correspondiente a la instalación local.

También es posible utilizar MySQL Workbench.

### 8.3. Ejecutar los scripts

Desde el cliente de MySQL:

```sql
SOURCE D:/ruta/Proyecto-Sistema05/database/schema.sql;
SOURCE D:/ruta/Proyecto-Sistema05/database/seed.sql;
```

Sustituir las rutas por la ubicación real del repositorio.

Ejecutar primero schema.sql y posteriormente seed.sql.

### 8.4. Verificar la base de datos

```sql
USE recoleccion_reciclables;

SHOW TABLES;
```

Se deben encontrar las siguientes tablas:

| Tabla | Responsabilidad |
|---|---|
| usuarios | Cuentas, hashes de contraseñas y roles |
| categorias | Clasificación de materiales reciclables |
| solicitudes | Información de recolección, ubicación y estado |
| historial | Registro de acciones sobre las solicitudes |
| evidencias | Metadatos de fotografías |

### 8.5. Consultar los datos iniciales

```sql
SELECT id, nombre, correo, rol
FROM usuarios;

SELECT id, nombre
FROM categorias;

SELECT id, usuario_id, categoria_id, estado, cancelada
FROM solicitudes;
```

En una base de datos recién inicializada con seed.sql se esperan:

- Dos usuarios de prueba.
- Cuatro categorías.
- Cuatro solicitudes de ejemplo.

### 8.6. Consideraciones

El archivo schema.sql utiliza instrucciones CREATE IF NOT EXISTS.

El archivo seed.sql incorpora mecanismos para evitar duplicados. Sin embargo, ejecutarlo nuevamente puede actualizar los nombres, roles y hashes de contraseña de las cuentas de prueba.

No ejecutar seed.sql sobre una base de datos de producción activa.

La inicialización y administración de la estructura de MySQL deben realizarse mediante una cuenta administrativa, no mediante la cuenta restringida del backend de producción.

## 9. Variables de entorno

### 9.1. Configuración local

Desde el directorio backend, crear una copia de .env.example.

En PowerShell:

```powershell
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
}
```

Si el archivo .env ya existe, conservarlo y agregar únicamente las variables necesarias.

Ejemplo de configuración:

```env
# Servidor
PORT=3000
NODE_ENV=development

# Origenes web autorizados
CORS_ORIGIN=http://localhost:8080,http://localhost:8081

# Base de datos
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=
DB_NAME=recoleccion_reciclables

# Pool de conexiones
DB_CONNECTION_LIMIT=10
DB_QUEUE_LIMIT=50
DB_CONNECT_TIMEOUT=5000
DB_MAX_IDLE=5
DB_IDLE_TIMEOUT=60000

# Autenticacion
JWT_SECRET=
JWT_EXPIRES_IN=1d

# Evidencias
UPLOADS_DIR=uploads

# Proxy de Railway
RATE_LIMIT_RAILWAY=false
```

Completar DB_PASSWORD y JWT_SECRET con los valores correspondientes al entorno local.

### 9.2. Descripción de las variables

| Variable | Descripción |
|---|---|
| PORT | Puerto HTTP del servidor |
| NODE_ENV | Entorno de ejecución |
| CORS_ORIGIN | Lista de orígenes web autorizados |
| DB_HOST | Dirección del servidor MySQL |
| DB_PORT | Puerto de MySQL |
| DB_USER | Usuario de conexión con MySQL |
| DB_PASSWORD | Contraseña de MySQL |
| DB_NAME | Nombre de la base de datos |
| DB_CONNECTION_LIMIT | Máximo de conexiones simultáneas |
| DB_QUEUE_LIMIT | Máximo de operaciones en espera de conexión |
| DB_CONNECT_TIMEOUT | Tiempo máximo para establecer una conexión |
| DB_MAX_IDLE | Máximo de conexiones inactivas conservadas |
| DB_IDLE_TIMEOUT | Tiempo de inactividad para liberar conexiones |
| JWT_SECRET | Clave privada para firmar y verificar tokens |
| JWT_EXPIRES_IN | Tiempo de vigencia de los tokens |
| UPLOADS_DIR | Directorio de almacenamiento de fotografías |
| RATE_LIMIT_RAILWAY | Habilita la identificación de IP mediante el proxy de Railway |

Los tiempos del pool de conexiones se expresan en milisegundos.

Las rutas relativas de UPLOADS_DIR se resuelven desde el directorio backend.

### 9.3. Generación del secreto JWT

Para generar una clave aleatoria:

```bash
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"
```

Guardar el resultado en JWT_SECRET.

El secreto debe mantenerse privado y no debe incluirse en capturas, documentación, commits ni archivos públicos.

### 9.4. Validación de configuración

El archivo server.js permite los siguientes entornos:

- development
- test
- production

Si NODE_ENV no se encuentra definido, se utiliza development.

En producción se verifica:

- Presencia de las variables obligatorias de autenticación, base de datos, CORS y almacenamiento.
- Longitud mínima de 64 caracteres para JWT_SECRET.
- Que DB_USER no corresponda a root.
- Que DB_PORT sea un puerto entero válido.
- Que UPLOADS_DIR sea una ruta absoluta.

El puerto HTTP también se valida antes de iniciar el servidor.

Si la configuración requerida no es válida, el proceso finaliza sin iniciar el servidor.

La comprobación de longitud de JWT_SECRET no garantiza por sí sola que el secreto tenga suficiente entropía. Por ello debe generarse mediante un mecanismo criptográficamente seguro.

## 10. Administración del pool de conexiones

La conexión con MySQL se encuentra centralizada en src/config/db.js mediante mysql2/promise.

El pool permite reutilizar conexiones, limitar el número de conexiones simultáneas y controlar la acumulación de operaciones pendientes.

### 10.1. Parámetros configurables

| Variable | Predeterminado | Intervalo admitido |
|---|---:|---|
| DB_CONNECTION_LIMIT | 10 | 1 a 100 |
| DB_QUEUE_LIMIT | 50 | 1 a 1000 |
| DB_CONNECT_TIMEOUT | 5000 | 1000 a 60000 ms |
| DB_MAX_IDLE | 5 | 0 a 100 |
| DB_IDLE_TIMEOUT | 60000 | 1000 a 600000 ms |

Cuando un parámetro numérico es inválido o se encuentra fuera del intervalo permitido, se utiliza su valor predeterminado.

DB_MAX_IDLE se ajusta para no superar el límite total de conexiones.

### 10.2. Parámetros adicionales

- waitForConnections: true.
- enableKeepAlive: true.
- keepAliveInitialDelay: 0.

DB_CONNECT_TIMEOUT corresponde al tiempo de establecimiento de una conexión.

No representa un límite para la duración de las consultas SQL ni para el tiempo de espera dentro de la cola.

### 10.3. Transacciones

Las operaciones que requieren consistencia entre múltiples consultas utilizan transacciones.

El procedimiento general consiste en:

1. Obtener una conexión del pool.
2. Iniciar la transacción.
3. Ejecutar las operaciones correspondientes.
4. Confirmar mediante commit.
5. Intentar rollback si ocurre un error.
6. Liberar la conexión mediante release.

Las operaciones de solicitudes utilizan transacciones para mantener la consistencia entre los cambios y su historial.

La carga de evidencias combina operaciones sobre MySQL y el sistema de archivos. Si ocurre un error, se intenta revertir la transacción y eliminar el archivo generado.

La base de datos y el sistema de archivos son recursos independientes, por lo que estas acciones de compensación no constituyen una transacción distribuida completamente atómica.

### 10.4. Recuperación de conexiones

Cuando MySQL deja de estar disponible, las operaciones dependientes de la base de datos pueden devolver HTTP 503.

El pool permite establecer nuevas conexiones cuando MySQL vuelve a estar disponible, sin requerir un reinicio manual del backend en condiciones normales.

Las operaciones de escritura fallidas no se reenvían automáticamente, debido al riesgo de generar duplicados.

## 11. Ejecución del backend

Desde el directorio backend:

### Modo desarrollo

```bash
npm run dev
```

Utiliza node --watch para reiniciar el servidor cuando se modifican archivos del código.

### Modo normal

```bash
npm start
```

Ejecuta server.js mediante Node.js.

El servidor escucha en 0.0.0.0 y utiliza el puerto configurado mediante PORT.

Ejemplo de salida local:

```text
Servidor escuchando en 0.0.0.0:3000
Entorno de ejecución: development
API local: http://localhost:3000/api
```

## 12. Autenticación y autorización

### 12.1. Registro de usuarios

El registro público permite crear cuentas con rol usuario.

El cliente proporciona:

- Nombre.
- Correo electrónico.
- Contraseña.

El backend valida los datos, normaliza el correo electrónico y verifica que no exista una cuenta registrada con el mismo correo.

La contraseña se almacena mediante un hash bcrypt con un factor de costo de 10.

No se almacenan contraseñas en texto plano.

El registro público no permite obtener permisos de operador.

### 12.2. Inicio de sesión

El usuario envía sus credenciales mediante:

```http
POST /api/auth/login
```

El backend:

1. Valida el formato de los datos.
2. Busca el usuario mediante su correo.
3. Verifica la contraseña mediante bcrypt.
4. Comprueba que el rol sea válido.
5. Genera un token JWT firmado mediante HS256.
6. Devuelve el token y los datos públicos del usuario.

El inicio de sesión realiza una comparación bcrypt auxiliar cuando el correo no existe, con el objetivo de reducir diferencias temporales entre respuestas.

Tanto un correo inexistente como una contraseña incorrecta generan el mensaje:

```json
{
    "error": "Credenciales incorrectas"
}
```

### 12.3. Contenido del JWT

El token contiene el identificador y el rol del usuario, además de las marcas temporales generadas durante su emisión.

Su vigencia se establece mediante JWT_EXPIRES_IN.

En producción se utiliza una vigencia de un día.

El JWT está firmado, no cifrado. Por lo tanto, no debe contener contraseñas ni otros datos sensibles.

### 12.4. Verificación del token

Los endpoints protegidos requieren:

```http
Authorization: Bearer TOKEN_JWT
```

El middleware verificarToken realiza las siguientes comprobaciones:

1. Existencia del encabezado Authorization.
2. Formato Bearer y estructura del JWT.
3. Firma válida mediante HS256.
4. Vigencia del token.
5. Identificador entero positivo.
6. Rol válido.
7. Existencia del usuario en MySQL.
8. Coincidencia entre el rol del token y el rol actual del usuario.

Después de validar estos elementos, se asigna req.usuario con los datos vigentes obtenidos de MySQL.

Si el token es inválido, está vencido o el usuario ya no conserva el rol correspondiente, la API devuelve HTTP 401.

La validación de identidad depende de la disponibilidad de MySQL.

### 12.5. Flujo de autenticación

```mermaid
sequenceDiagram
    participant F as Flutter
    participant A as API REST
    participant M as MySQL

    F->>A: POST /api/auth/login
    A->>M: Consultar usuario
    M-->>A: Usuario y hash
    A->>A: Verificar contraseña con bcrypt
    A->>A: Generar JWT HS256
    A-->>F: Token y datos del usuario

    F->>A: Petición con Bearer Token
    A->>A: Verificar firma y expiración
    A->>M: Consultar identidad y rol vigente
    M-->>A: Identidad y rol
    A->>A: Verificar permisos y reglas de negocio
    A-->>F: Respuesta HTTP
```

### 12.6. Autorización por roles

El middleware requiereRol permite restringir determinadas operaciones a uno o varios roles.

| Operación | Usuario | Operador |
|---|---|---|
| Consultar perfil propio | Sí | Sí |
| Consultar categorías | Sí | Sí |
| Crear y modificar categorías | No | Sí |
| Crear solicitudes | Sí | No |
| Consultar solicitudes propias | Sí | Sí |
| Consultar todas las solicitudes | No | Sí |
| Modificar solicitudes propias permitidas | Sí | No |
| Cancelar solicitudes propias permitidas | Sí | No |
| Actualizar estado de solicitudes | No | Sí |
| Registrar cantidad recolectada | No | Sí |
| Consultar historial | Propias | Todas |
| Agregar evidencias | Propias permitidas | No canceladas |
| Consultar evidencias | Propias | Todas |

La autorización por roles se complementa con las comprobaciones de propiedad y estado realizadas por los servicios.

Las restricciones de la interfaz Flutter no sustituyen las validaciones del backend.

### 12.7. Administración de operadores

Las cuentas de operador se preparan mediante procedimientos administrativos controlados.

El archivo seed.sql proporciona una cuenta de operador para desarrollo.

En producción, la asignación de roles debe realizarse mediante una cuenta administrativa autorizada.

La API pública no proporciona un endpoint para asignar el rol operador.

### 12.8. Limitaciones de la autenticación

El sistema utiliza tokens con expiración y validación del rol vigente.

No implementa un mecanismo general de revocación individual de tokens ni un sistema de refresh tokens.

El cierre de sesión elimina la sesión del cliente, pero no invalida por sí mismo un JWT que continúe vigente.

Por ello, los tokens deben tratarse como credenciales privadas.

## 13. Endpoints de la API REST

La API proporciona 19 endpoints funcionales principales.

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

Los permisos se encuentran sujetos a las reglas de negocio de cada operación.

Para consultar las estructuras JSON, parámetros, validaciones y respuestas específicas, revisar el [contrato de la API REST](../docs/api-contract.md).

### 13.1. Endpoints auxiliares

Los siguientes endpoints se encuentran disponibles únicamente cuando NODE_ENV es development o test:

- GET /api/prueba/protegida
- GET /api/prueba/solo-operador

Estas rutas permiten comprobar los middlewares de autenticación y autorización.

En producción no se registran y devuelven HTTP 404.

## 14. Reglas de negocio

### 14.1. Categorías

- Las categorías representan tipos de materiales reciclables.
- Sus nombres son obligatorios.
- Admiten hasta 80 caracteres.
- No pueden existir nombres duplicados.
- Solo el operador puede crear o modificar categorías.
- No existe un endpoint público para eliminar categorías.

### 14.2. Solicitudes

Cada solicitud pertenece al usuario que la registra y se encuentra asociada a una categoría.

El identificador del propietario se obtiene de la identidad autenticada, no de un identificador proporcionado por el cliente.

Los usuarios únicamente pueden consultar sus propias solicitudes.

Los operadores pueden consultar todas las solicitudes.

### 14.3. Estados

El flujo de estados permitido es:

```mermaid
flowchart LR
    A[solicitada] --> B[aceptada]
    B --> C[en_recoleccion]
    C --> D[finalizada]
```

Las transiciones son controladas por el backend.

Solo el operador puede avanzar el estado de una solicitud.

### 14.4. Cancelación

La cancelación se representa mediante el campo booleano cancelada.

Una solicitud cancelada:

- Conserva su identificador.
- Conserva su estado original.
- Permanece registrada en MySQL.
- No puede modificarse.
- No puede avanzar de estado.
- No puede recibir nuevas evidencias.

El propietario únicamente puede cancelar solicitudes en estado solicitada que no hayan sido canceladas previamente.

Para consultar solicitudes canceladas puede utilizarse:

```http
GET /api/solicitudes?cancelada=true
```

Para consultar solicitudes activas de un estado específico:

```http
GET /api/solicitudes?estado=solicitada&cancelada=false
```

### 14.5. Cantidad recolectada

Una solicitud no puede finalizarse si no se registra una cantidad recolectada mayor que cero.

La cantidad se expresa en kilogramos.

Ejemplo de finalización:

```json
{
    "estado": "finalizada",
    "cantidad_recolectada": 15.5
}
```

### 14.6. Historial

El historial registra acciones relevantes realizadas sobre las solicitudes:

- Creación.
- Modificación.
- Cambio de estado.
- Cancelación.

Los registros permiten consultar las acciones realizadas y los cambios asociados a cada solicitud.

## 15. Almacenamiento de evidencias fotográficas

### 15.1. Recepción de archivos

Las fotografías se reciben mediante multipart/form-data.

Endpoint:

```http
POST /api/solicitudes/:id/evidencias
```

Campo requerido:

```text
imagen
```

Características:

- Una fotografía por petición.
- Tamaño máximo de 5 MB.
- Formatos JPEG, PNG y WebP.
- Validación mediante firmas binarias.
- Rechazo de campos multipart adicionales.
- Nombres únicos generados mediante UUID.
- Registro de metadatos en MySQL.

La validación de firmas binarias permite identificar los formatos admitidos, pero no constituye un análisis exhaustivo del contenido ni una detección de archivos maliciosos.

### 15.2. Permisos

El propietario puede agregar evidencias cuando su solicitud permanece en estado solicitada y no está cancelada.

El operador puede agregar evidencias a solicitudes no canceladas.

La consulta de evidencias requiere autenticación y permisos sobre la solicitud correspondiente.

### 15.3. Directorios de almacenamiento

| Entorno | Directorio |
|---|---|
| Desarrollo local | backend/uploads |
| Producción | /data/uploads |

El directorio se configura mediante UPLOADS_DIR.

El backend crea el directorio cuando resulta necesario.

### 15.4. Registro de evidencias

El procedimiento general consiste en:

1. Verificar la identidad y permisos del usuario.
2. Validar el archivo recibido.
3. Consultar y bloquear el registro de la solicitud durante la transacción.
4. Comprobar su estado y condición de cancelación.
5. Generar un nombre único para la fotografía.
6. Guardar el archivo.
7. Registrar sus metadatos en MySQL.
8. Confirmar la transacción.

Cuando ocurre un error, se intenta revertir la transacción y eliminar el archivo generado.

### 15.5. Consulta de fotografías

Para consultar los metadatos:

```http
GET /api/solicitudes/:id/evidencias
```

Para obtener el archivo:

```http
GET /api/evidencias/:id/archivo
```

Ambas operaciones requieren un token JWT válido.

Las fotografías no se exponen mediante un directorio público de archivos estáticos.

### 15.6. Evidencias adicionales

El backend permite agregar nuevas evidencias a una solicitud existente siempre que se cumplan sus permisos y reglas de negocio.

La carga de una fotografía nueva no reemplaza ni elimina las fotografías anteriores.

No existe un endpoint para eliminar o reemplazar evidencias individuales.

Cuando Flutter registra una solicitud y posteriormente carga una fotografía, se realizan dos peticiones independientes.

Si la fotografía no puede cargarse, la solicitud previamente creada puede permanecer registrada.

El cliente debe conservar el identificador de la solicitud y evitar crear un nuevo registro únicamente para reintentar la carga.

## 16. Seguridad del backend

### 16.1. Protección de contraseñas

Las contraseñas se almacenan mediante bcrypt con un factor de costo de 10.

El registro requiere una contraseña de al menos ocho caracteres y establece un límite de 72 bytes.

Los hashes no se incluyen en las respuestas de la API.

### 16.2. Encabezados HTTP

Helmet incorpora encabezados HTTP de seguridad.

Entre las medidas configuradas se encuentran:

- Deshabilitación del encabezado X-Powered-By.
- HSTS en producción.
- Política Cross-Origin-Resource-Policy compatible con el consumo de evidencias desde otros orígenes.
- Encabezados de seguridad adicionales proporcionados por Helmet.

Las rutas de autenticación incluyen Cache-Control: no-store.

### 16.3. Límite de peticiones JSON

El servidor establece un límite de 100 KB para los cuerpos JSON.

Las fotografías utilizan un límite independiente mediante Multer.

Los cuerpos que superan el límite permitido pueden generar HTTP 413.

### 16.4. Configuración de CORS

Los orígenes web autorizados se configuran mediante CORS_ORIGIN.

La lista contiene orígenes completos separados por comas.

Cada origen debe coincidir con el esquema, host y puerto utilizado por el cliente Web.

Ejemplo local:

```env
CORS_ORIGIN=http://localhost:8080,http://localhost:8081
```

Configuración de producción:

```env
CORS_ORIGIN=https://proyecto-sistema05.onrender.com,http://localhost:8080,http://localhost:8081
```

Métodos autorizados mediante CORS:

- GET
- HEAD
- POST
- PUT
- PATCH
- OPTIONS

Encabezados permitidos:

- Content-Type
- Authorization

La autenticación utiliza Bearer Token, no cookies.

Los orígenes no autorizados no reciben el encabezado Access-Control-Allow-Origin. El navegador restringe el acceso a la respuesta.

Los clientes nativos y Postman pueden realizar peticiones sin encabezado Origin.

CORS no sustituye la autenticación ni la autorización.

### 16.5. Limitación de peticiones

El middleware express-rate-limit establece los siguientes límites:

| Operación | Límite | Periodo |
|---|---|---|
| Inicio de sesión | 10 intentos fallidos por IP | 15 minutos |
| Registro | 5 peticiones por IP | 60 minutos |
| Carga de evidencias | 20 peticiones por usuario autenticado | 15 minutos |

Al superar el límite, la API devuelve HTTP 429.

Ejemplo:

```json
{
    "error": "Demasiados intentos de inicio de sesión. Intenta nuevamente más tarde."
}
```

Las respuestas de las rutas limitadas incluyen información mediante los encabezados RateLimit y RateLimit-Policy.

Las respuestas de bloqueo incluyen Retry-After.

### 16.6. Identificación de IP en Railway

El middleware utiliza el encabezado X-Real-IP cuando:

- NODE_ENV es production.
- RATE_LIMIT_RAILWAY es true.
- El encabezado contiene una dirección IP válida.

En otros casos utiliza la dirección obtenida mediante Express o la conexión del socket.

En el despliegue actual de Railway se habilitó:

```env
RATE_LIMIT_RAILWAY=true
```

Esta configuración se utiliza bajo el supuesto de que el proxy público de Railway controla el encabezado X-Real-IP.

Durante las pruebas se comprobó el comportamiento de los contadores frente a encabezados enviados por el cliente y peticiones realizadas desde diferentes conexiones.

No se debe habilitar esta opción en otros entornos sin verificar previamente el comportamiento y la confiabilidad de su proxy.

### 16.7. Limitaciones del rate limiting

Los contadores se almacenan en memoria.

Por lo tanto:

- Se reinician cuando se reinicia el proceso.
- No se comparten entre múltiples instancias.
- No constituyen un sistema distribuido de protección contra ataques.

Para una infraestructura con múltiples réplicas sería necesario utilizar un almacenamiento compartido para los contadores.

### 16.8. Seguridad de los registros

La utilidad src/utils/logger.js centraliza los registros de errores y advertencias.

Los errores inesperados utilizan mensajes controlados.

Durante las pruebas realizadas no se observó exposición de contraseñas, tokens ni secretos en los registros evaluados.

Esto no constituye una garantía de ausencia de información sensible en todos los escenarios posibles.

### 16.9. Protección de secretos

No deben incorporarse al repositorio:

- Archivos .env reales.
- Contraseñas de MySQL.
- Secretos JWT.
- Tokens de autenticación.
- Credenciales de Railway.
- Fotografías privadas.
- Archivos de dependencias generadas.

El archivo .env.example únicamente proporciona nombres de variables y valores de ejemplo no sensibles.

## 17. Manejo de errores HTTP

El middleware src/middlewares/errorHandler.js centraliza el tratamiento de errores.

### 17.1. Códigos de respuesta

| Código | Descripción |
|---|---|
| 200 | Operación exitosa |
| 201 | Recurso creado |
| 204 | Respuesta sin contenido, utilizada en preflight CORS autorizado |
| 400 | Datos inválidos o regla de negocio incumplida |
| 401 | Token ausente, inválido o vencido |
| 403 | Permisos insuficientes |
| 404 | Recurso no encontrado |
| 409 | Conflicto con el recurso |
| 413 | Cuerpo JSON o archivo demasiado grande |
| 429 | Límite de peticiones superado |
| 500 | Error interno del servidor |
| 503 | Servicio temporalmente no disponible |

### 17.2. Formato general

```json
{
    "error": "Descripción del error"
}
```

### 17.3. Error de autenticación

HTTP 401:

```json
{
    "error": "Token ausente, inválido o vencido"
}
```

### 17.4. Error de autorización

HTTP 403:

```json
{
    "error": "No tienes permisos para realizar esta acción"
}
```

### 17.5. Ruta inexistente

HTTP 404:

```json
{
    "error": "Ruta no encontrada"
}
```

### 17.6. JSON inválido

HTTP 400:

```json
{
    "error": "El cuerpo de la petición no es un JSON válido"
}
```

### 17.7. Cuerpo JSON demasiado grande

HTTP 413:

```json
{
    "error": "El cuerpo de la petición supera el tamaño máximo permitido"
}
```

### 17.8. Archivo demasiado grande

HTTP 413:

```json
{
    "error": "La imagen supera el tamaño máximo permitido"
}
```

### 17.9. Error interno

HTTP 500:

```json
{
    "error": "Error interno del servidor"
}
```

### 17.10. Indisponibilidad de MySQL

HTTP 503:

```json
{
    "error": "El servicio de base de datos no está disponible temporalmente"
}
```

La utilidad dbErrors.js identifica errores de conexión y determinadas condiciones de saturación del pool.

Este error no debe interpretarse como una credencial inválida.

El endpoint /api/health/db conserva su formato específico:

```json
{
    "status": "error",
    "message": "No fue posible conectar con la base de datos"
}
```

## 18. Verificación del funcionamiento

Las siguientes peticiones pueden realizarse mediante Postman.

Se puede configurar una variable de entorno de Postman denominada BASE_URL.

Valor local:

```text
http://localhost:3000/api
```

Valor de producción:

```text
https://proyecto-sistema05-production.up.railway.app/api
```

### 18.1. Estado del servidor

Método: GET.

URL:

```text
{{BASE_URL}}/health
```

Autenticación: no requerida.

Respuesta esperada: HTTP 200.

```json
{
    "status": "ok",
    "message": "API de Recolección de Reciclables funcionando"
}
```

### 18.2. Estado de MySQL

Método: GET.

URL:

```text
{{BASE_URL}}/health/db
```

Autenticación: no requerida.

Respuesta esperada: HTTP 200.

```json
{
    "status": "ok",
    "message": "Conexión con la base de datos establecida correctamente"
}
```

### 18.3. Inicio de sesión

Método: POST.

URL:

```text
{{BASE_URL}}/auth/login
```

Autenticación: no requerida.

Body JSON de ejemplo:

```json
{
    "correo": "usuario.prueba@example.com",
    "password": "CONTRASENA_DE_PRUEBA"
}
```

Utilizar una cuenta válida del entorno correspondiente.

Respuesta esperada: HTTP 200 con el token JWT y los datos públicos del usuario.

### 18.4. Usuario autenticado

Método: GET.

URL:

```text
{{BASE_URL}}/auth/me
```

Autenticación:

```http
Authorization: Bearer TOKEN_JWT
```

Respuesta esperada: HTTP 200 con el identificador, nombre, correo y rol del usuario.

### 18.5. Consulta de categorías

Método: GET.

URL:

```text
{{BASE_URL}}/categorias
```

Autenticación: Bearer Token.

Respuesta esperada: HTTP 200.

### 18.6. Consulta de solicitudes

Método: GET.

URL:

```text
{{BASE_URL}}/solicitudes
```

Autenticación: Bearer Token.

Respuesta esperada: HTTP 200.

El contenido depende del rol del usuario autenticado.

## 19. Acceso desde diferentes dispositivos

### 19.1. Entorno local

| Plataforma | URL base |
|---|---|
| Flutter Web | http://localhost:3000/api |
| Windows | http://localhost:3000/api |
| Emulador Android | http://10.0.2.2:3000/api |
| Dispositivo físico | http://IP_DE_LA_PC:3000/api |

Para acceder desde un dispositivo físico:

1. Conectar la computadora y el dispositivo a la misma red local de confianza.
2. Ejecutar ipconfig.
3. Identificar la dirección IPv4 del adaptador activo.
4. Iniciar el backend.
5. Permitir el acceso al puerto correspondiente en el firewall, si es necesario.
6. Configurar API_BASE_URL en Flutter.

Ejemplo:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.100:3000/api
```

Sustituir la dirección por la correspondiente a la computadora.

El acceso HTTP local también depende de las políticas de red de la plataforma y de la configuración de la aplicación.

### 19.2. Entorno de producción

Las aplicaciones utilizan la siguiente URL base:

```text
https://proyecto-sistema05-production.up.railway.app/api
```

Ejemplo:

```bash
flutter run --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

No es necesario que los dispositivos se encuentren en la misma red local.

## 20. Despliegue en Railway

### 20.1. Infraestructura de producción

El sistema se encuentra desplegado dentro del proyecto Sistema-Recoleccion-Reciclables de Railway.

La infraestructura está compuesta por:

- Un servicio backend Node.js.
- Un servicio MySQL.
- Un volumen persistente para MySQL.
- Un volumen independiente para evidencias.
- Una red privada para la comunicación entre servicios.
- Un dominio público HTTPS para la API.

Flutter Web se encuentra publicado de manera independiente en Render.

### 20.2. Configuración del servicio backend

| Parámetro | Configuración |
|---|---|
| Plataforma | Railway |
| Proyecto | Sistema-Recoleccion-Reciclables |
| Entorno | production |
| Servicio | Proyecto-Sistema05 |
| Repositorio | Proyecto-Final-PM/Proyecto-Sistema05 |
| Rama | main |
| Directorio raíz | /backend |
| Node.js | 24.x |
| Comando de inicio | npm start |
| Healthcheck | /api/health |
| Dirección de escucha | 0.0.0.0 |
| Puerto | Proporcionado por Railway |
| Protocolo público | HTTPS |

El despliegue inicial se realizó mediante una rama independiente de desarrollo.

Después de aprobar e integrar los cambios, el servicio quedó vinculado a main.

### 20.3. Procedimiento de configuración

Para reproducir el despliegue:

1. Crear un proyecto en Railway.
2. Crear un servicio MySQL.
3. Verificar que MySQL disponga de almacenamiento persistente.
4. Inicializar el esquema mediante database/schema.sql.
5. Crear una cuenta MySQL exclusiva para el backend.
6. Conectar el repositorio de GitHub a un servicio backend.
7. Seleccionar la rama main.
8. Establecer /backend como directorio raíz.
9. Configurar npm start como comando de inicio.
10. Configurar las variables de entorno.
11. Agregar un volumen persistente para las evidencias.
12. Establecer /data como punto de montaje.
13. Configurar /api/health como ruta de comprobación.
14. Generar el dominio público HTTPS.
15. Realizar el despliegue.
16. Verificar el funcionamiento del servidor y MySQL.
17. Ejecutar las pruebas de autenticación y operaciones protegidas.

La creación de cuentas administrativas, la configuración de secretos y la inicialización de la base de datos deben realizarse mediante accesos autorizados.

### 20.4. Variables de producción

Las variables se administran directamente desde Railway.

| Variable | Configuración |
|---|---|
| NODE_ENV | production |
| DB_HOST | Referencia privada al servicio MySQL |
| DB_PORT | Referencia al puerto de MySQL |
| DB_USER | reciclables_app |
| DB_PASSWORD | Contraseña privada de la cuenta de aplicación |
| DB_NAME | recoleccion_reciclables |
| DB_CONNECTION_LIMIT | 10 |
| DB_QUEUE_LIMIT | 50 |
| DB_CONNECT_TIMEOUT | 5000 |
| DB_MAX_IDLE | 5 |
| DB_IDLE_TIMEOUT | 60000 |
| JWT_SECRET | Secreto aleatorio privado |
| JWT_EXPIRES_IN | 1d |
| CORS_ORIGIN | Render y orígenes locales autorizados |
| UPLOADS_DIR | /data/uploads |
| RATE_LIMIT_RAILWAY | true |

La variable PORT es proporcionada automáticamente por Railway.

Las referencias internas utilizadas para MySQL son:

```env
DB_HOST=${{MySQL.MYSQLHOST}}
DB_PORT=${{MySQL.MYSQLPORT}}
```

DB_USER y DB_PASSWORD corresponden a la cuenta restringida de aplicación.

No se deben utilizar las credenciales administrativas de MySQL para ejecutar el backend.

### 20.5. Configuración de MySQL

El servicio MySQL se encuentra dentro del mismo proyecto de Railway.

La base de datos utilizada por el sistema es recoleccion_reciclables.

Railway puede mostrar inicialmente una base de datos predeterminada denominada railway. La variable DB_NAME determina explícitamente la base utilizada por el backend.

La comunicación entre el backend y MySQL se realiza mediante la red privada.

No se requiere exponer públicamente el puerto de MySQL.

### 20.6. Privilegios mínimos

En producción se utiliza una cuenta exclusiva denominada reciclables_app.

Los privilegios asignados corresponden a las operaciones requeridas por la aplicación.

| Tabla | Privilegios |
|---|---|
| usuarios | SELECT, INSERT |
| categorias | SELECT, INSERT, UPDATE |
| solicitudes | SELECT, INSERT, UPDATE |
| historial | SELECT, INSERT |
| evidencias | SELECT, INSERT |

La cuenta no requiere permisos para:

- Eliminar tablas.
- Modificar la estructura de la base de datos.
- Eliminar registros.
- Administrar usuarios de MySQL.
- Otorgar privilegios.

Para preparar una cuenta equivalente, un administrador autorizado puede utilizar las siguientes instrucciones como referencia:

```sql
CREATE USER 'reciclables_app'@'%'
IDENTIFIED BY 'SUSTITUIR_POR_SECRETO_SEGURO';

GRANT SELECT, INSERT
ON recoleccion_reciclables.usuarios
TO 'reciclables_app'@'%';

GRANT SELECT, INSERT, UPDATE
ON recoleccion_reciclables.categorias
TO 'reciclables_app'@'%';

GRANT SELECT, INSERT, UPDATE
ON recoleccion_reciclables.solicitudes
TO 'reciclables_app'@'%';

GRANT SELECT, INSERT
ON recoleccion_reciclables.historial
TO 'reciclables_app'@'%';

GRANT SELECT, INSERT
ON recoleccion_reciclables.evidencias
TO 'reciclables_app'@'%';
```

Estas instrucciones son ejemplos de configuración inicial.

No deben ejecutarse nuevamente sobre la cuenta de producción existente sin revisar previamente su configuración.

El valor SUSTITUIR_POR_SECRETO_SEGURO es un marcador de ejemplo, no una contraseña válida para producción.

### 20.7. Verificación de privilegios

Desde una cuenta administrativa autorizada:

```sql
SHOW GRANTS FOR 'reciclables_app'@'%';
```

Se debe comprobar que los privilegios correspondan a los permisos requeridos por el backend.

Durante las pruebas funcionales se verificó que las operaciones principales de la API funcionan utilizando esta cuenta restringida.

### 20.8. Almacenamiento persistente

El backend utiliza un volumen independiente para las fotografías.

| Parámetro | Configuración |
|---|---|
| Volumen | proyecto-sistema05-volume |
| Punto de montaje | /data |
| Directorio de fotografías | /data/uploads |

MySQL utiliza su propio volumen persistente.

La separación permite conservar los datos y las fotografías independientemente de los archivos temporales del contenedor del backend.

La persistencia depende de conservar los volúmenes correctamente asociados a los servicios.

No deben eliminarse ni reemplazarse los volúmenes sin realizar respaldos y revisar los efectos correspondientes.

La comprobación específica de persistencia después de redespliegues se documenta en las actividades de base de datos y almacenamiento.

### 20.9. Configuración de CORS en producción

El backend autoriza el dominio de Flutter Web publicado en Render.

Configuración utilizada:

```env
CORS_ORIGIN=https://proyecto-sistema05.onrender.com,http://localhost:8080,http://localhost:8081
```

Los orígenes locales se conservaron para facilitar las pruebas de integración.

Cuando ya no sean necesarios, pueden retirarse de la configuración de producción.

### 20.10. Healthcheck

Railway utiliza la ruta:

```text
/api/health
```

Esta ruta verifica que el servidor HTTP se encuentra disponible.

La conexión con MySQL se comprueba de forma independiente mediante:

```text
/api/health/db
```

Un resultado exitoso en /api/health no garantiza que MySQL se encuentre disponible.

### 20.11. Actualizaciones del backend

El servicio se encuentra vinculado a la rama main.

Para integrar una actualización:

1. Implementar los cambios en una rama independiente.
2. Ejecutar las pruebas correspondientes.
3. Crear un Pull Request.
4. Obtener la aprobación de otro integrante.
5. Integrar los cambios en main.
6. Verificar el despliegue correspondiente en Railway.
7. Revisar los registros del servicio.
8. Consultar los endpoints de salud.
9. Ejecutar las pruebas funcionales afectadas.

Los despliegues del backend no deben utilizarse como sustituto de un procedimiento controlado de actualización del esquema de MySQL.

## 21. Usuarios y herramientas de prueba

### 21.1. Cuentas locales

El archivo seed.sql proporciona cuentas de desarrollo:

| Correo | Rol |
|---|---|
| usuario.prueba@example.com | usuario |
| operador.prueba@example.com | operador |

Las contraseñas no se incluyen en este documento.

Si no se dispone de las contraseñas correspondientes, deben establecerse nuevas credenciales de desarrollo mediante un procedimiento autorizado.

### 21.2. Categorías iniciales

- Plástico.
- Papel.
- Vidrio.
- Metal.

### 21.3. Solicitudes iniciales

| Categoría | Estado |
|---|---|
| Plástico | solicitada |
| Papel | aceptada |
| Vidrio | en_recoleccion |
| Metal | finalizada |

La solicitud finalizada contiene una cantidad recolectada de 12.50 kg.

### 21.4. Generador auxiliar de tokens

El archivo scripts/generar-token.js permite generar tokens auxiliares para pruebas.

```bash
node scripts/generar-token.js
```

El script restringe su ejecución a los entornos development y test.

Los tokens generados deben tratarse como credenciales privadas.

Para las pruebas funcionales se recomienda utilizar POST /api/auth/login.

## 22. Resultados de las pruebas

Durante las distintas etapas del desarrollo se realizaron pruebas funcionales, de autorización, robustez, disponibilidad, seguridad e integración.

Las herramientas utilizadas fueron:

- Postman.
- PowerShell.
- Cliente de MySQL.
- Sistema de archivos.
- Flutter Web.
- Registros del backend y Railway.

### 22.1. Categorías y evidencias

| Módulo | Comprobaciones realizadas |
|---|---:|
| Categorías | 15 |
| Evidencias fotográficas | 36 |

Se verificaron:

- Operaciones exitosas.
- Validación de datos.
- Permisos por rol.
- Restricciones de propiedad.
- Formatos y tamaños de fotografías.
- Protección de archivos.
- Consulta de metadatos.
- Persistencia local después de reiniciar el servidor.

### 22.2. Robustez y recuperación

| Bloque | Resultado |
|---|---|
| Funcionamiento normal | 6/6 |
| Manejo de errores y permisos | 6/6 |
| Indisponibilidad de MySQL | 6/6 |
| Recuperación del servicio | 6/6 |
| Total | 24/24 |

Durante estas pruebas se comprobó que:

- El backend permanece activo cuando MySQL deja de estar disponible.
- Las operaciones dependientes de MySQL devuelven HTTP 503.
- El endpoint de salud general continúa disponible.
- El backend recupera las conexiones cuando MySQL vuelve a funcionar.
- Las operaciones de escritura vuelven a estar disponibles.
- El proceso conserva su identificador durante la interrupción y recuperación evaluadas.
- Los registros examinados no exponen información sensible.

### 22.3. Despliegue inicial en Railway

| Prueba | Resultado |
|---|---|
| Acceso público mediante HTTPS | Aprobado |
| Verificación de conexión con MySQL | Aprobado |
| Rutas de desarrollo deshabilitadas | Aprobado |
| Registro de usuario | Aprobado |
| Verificación del usuario en MySQL | Aprobado |
| Inicio de sesión | Aprobado |
| Consulta de categorías | Aprobado |
| Consulta de solicitudes | Aprobado |
| Total | 8/8 |

Los resultados confirmaron el funcionamiento inicial del backend desplegado y su comunicación con MySQL.

### 22.4. Seguridad y configuración final

Durante el issue de seguridad se reportaron 94 comprobaciones exitosas.

| Bloque | Comprobaciones aprobadas |
|---|---:|
| Funcionamiento con usuario MySQL restringido | 16 |
| Validación de configuración del servidor | 12 |
| Configuración HTTP, Helmet y CORS | 12 |
| Validación de autenticación JWT | 17 |
| Limitación de peticiones y rutas | 11 |
| Servicio de autenticación | 12 |
| Restricciones de carga de archivos | 2 |
| Manejo de errores JSON | 2 |
| Restricción del generador de tokens | 2 |
| Rotación de credenciales locales | 2 |
| CORS definitivo en producción | 2 |
| Identificación de IP mediante Railway | 2 |
| Verificación final de rutas y permisos | 2 |
| Total | 94 |

También se realizó una revisión de dependencias mediante npm audit --omit=dev, sin vulnerabilidades reportadas en el momento de la comprobación.

Se verificó el funcionamiento de las operaciones principales utilizando la cuenta restringida de MySQL.

La revisión incluyó archivos de configuración, restricciones de autenticación, límites de peticiones y protección de evidencias.

### 22.5. Pruebas integrales de producción

Se realizaron ocho grupos de pruebas utilizando la API desplegada en Railway.

| Grupo | Comprobación | Resultado |
|---|---|---|
| 1 | Inicio de sesión y generación de JWT | Aprobado |
| 2 | Restricción de acceso a solicitudes ajenas | Aprobado |
| 3 | Creación de categorías como operador | Aprobado |
| 4 | Consulta de solicitudes canceladas | Aprobado |
| 5 | Rechazo de finalización con cantidad igual a cero | Aprobado |
| 6 | Finalización válida y registro en historial | Aprobado |
| 7 | Carga de evidencias como operador | Aprobado |
| 8 | Consulta de evidencias y descarga de archivos | Aprobado |
| | Total | 8/8 grupos |

Algunos grupos comprenden más de una petición HTTP.

Estas pruebas confirmaron el funcionamiento de los módulos principales de la API y las reglas de negocio evaluadas.

### 22.6. Resumen de resultados

| Etapa | Resultado reportado |
|---|---|
| Categorías | 15 comprobaciones |
| Evidencias | 36 comprobaciones |
| Robustez | 24/24 |
| Despliegue inicial | 8/8 |
| Seguridad | 94 comprobaciones aprobadas |
| Integración en producción | 8/8 grupos |

Los resultados corresponden a distintas etapas del desarrollo.

Pueden existir comprobaciones repetidas entre bloques, por lo que no deben sumarse como si fueran pruebas independientes de una única suite automatizada.

Las evidencias correspondientes se encuentran asociadas a los Issues y Pull Requests del proyecto.

## 23. Alcance y limitaciones

Las pruebas realizadas permiten verificar las funcionalidades, permisos y reglas de negocio evaluadas.

Sin embargo, el proyecto presenta las siguientes limitaciones técnicas:

- No se realizaron pruebas exhaustivas de estrés o saturación del pool.
- No se implementó un sistema distribuido de rate limiting.
- Los contadores de peticiones se reinician con el proceso.
- No existe un mecanismo general de revocación individual de JWT.
- No se implementaron refresh tokens.
- No existe un mecanismo de idempotencia para todas las operaciones de escritura.
- La carga de archivos y el registro en MySQL utilizan acciones de compensación, no una transacción distribuida.
- No se proporciona eliminación individual de evidencias mediante la API.
- La revisión de seguridad no constituye una auditoría exhaustiva ni una prueba de penetración.

Las validaciones finales de las aplicaciones Android y Windows, así como las pruebas específicas de persistencia en producción, se documentan en las actividades correspondientes de los integrantes responsables.

## 24. Solución de problemas

### 24.1. El backend no inicia

Verificar:

- Versión de Node.js.
- Instalación de dependencias.
- Existencia de las variables requeridas.
- Valor de NODE_ENV.
- Validez del puerto.
- Configuración de JWT_SECRET.

Ejecutar:

```bash
npm ci
npm start
```

### 24.2. Puerto ocupado

En PowerShell:

```powershell
Get-NetTCPConnection -LocalPort 3000 -ErrorAction SilentlyContinue
```

Identificar el proceso que utiliza el puerto o configurar un puerto diferente mediante PORT.

Si se cambia el puerto, actualizar también la URL base de Flutter.

### 24.3. MySQL no está disponible

Verificar el servicio:

```powershell
Get-Service MySQL80
```

Comprobar:

- DB_HOST.
- DB_PORT.
- DB_USER.
- DB_PASSWORD.
- DB_NAME.
- Disponibilidad de MySQL.
- Permisos de la cuenta utilizada.

Consultar:

```text
GET /api/health/db
```

Si el resultado es HTTP 503, revisar la conectividad y los registros del servidor.

### 24.4. Token inválido

Si la API devuelve HTTP 401:

- Verificar el formato Bearer Token.
- Comprobar que el token no esté vencido.
- Iniciar sesión nuevamente.
- Verificar que la cuenta siga existiendo.
- Comprobar que el rol no haya cambiado.
- Verificar que JWT_SECRET no haya sido modificado.

### 24.5. Permisos insuficientes

Si la API devuelve HTTP 403:

- Comprobar el rol de la cuenta.
- Verificar la propiedad de la solicitud.
- Revisar los permisos del endpoint.

No se deben modificar los permisos del backend únicamente para evitar un error de autorización.

### 24.6. Error de CORS

Verificar que el origen de Flutter Web se encuentre incluido exactamente en CORS_ORIGIN.

Después de modificar la variable, reiniciar o redesplegar el backend según el entorno.

### 24.7. Error al cargar fotografías

Verificar:

- Campo multipart denominado imagen.
- Formato JPEG, PNG o WebP.
- Tamaño máximo de 5 MB.
- Ausencia de campos adicionales.
- Token válido.
- Permisos sobre la solicitud.
- Estado de la solicitud.
- Disponibilidad del directorio de almacenamiento.
- Disponibilidad de MySQL.

### 24.8. Límite de peticiones superado

Si la API devuelve HTTP 429, consultar Retry-After y esperar el tiempo correspondiente.

No reenviar peticiones repetidamente durante el periodo de bloqueo.

### 24.9. Problemas de despliegue

Desde Railway:

1. Revisar el estado del servicio.
2. Consultar los registros del despliegue.
3. Verificar las variables de entorno.
4. Comprobar la conexión privada con MySQL.
5. Revisar la configuración del volumen.
6. Consultar /api/health.
7. Consultar /api/health/db.
8. Ejecutar una petición autenticada.

No eliminar volúmenes ni restablecer la base de datos como primera medida de solución.

## 25. Mantenimiento y recomendaciones

Para mantener el backend operativo se recomienda:

- Revisar periódicamente las dependencias.
- Mantener Node.js y MySQL actualizados.
- Administrar los secretos mediante Railway.
- Rotar credenciales cuando exista una exposición.
- Conservar los privilegios mínimos de MySQL.
- Revisar los registros del servicio.
- Eliminar orígenes CORS que ya no sean necesarios.
- Realizar respaldos de MySQL y evidencias.
- Verificar la restauración de los respaldos.
- Ejecutar pruebas después de cada actualización.
- Revisar los datos y cuentas de prueba antes de la entrega.
- Mantener actualizados el README y el contrato de la API.

Los respaldos deben considerar tanto la base de datos como los archivos fotográficos, debido a la relación existente entre ambos recursos.

## 26. Documentación relacionada

- [README general del proyecto](../README.md)
- [Contrato de la API REST](../docs/api-contract.md)
- [Esquema de MySQL](../database/schema.sql)
- [Datos iniciales de desarrollo](../database/seed.sql)
- [Plantilla de variables de entorno](.env.example)
- [Repositorio de GitHub](https://github.com/Proyecto-Final-PM/Proyecto-Sistema05)
