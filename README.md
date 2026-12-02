# Proyecto-Sistema05

# Sistema de Recolección de Reciclables

Proyecto final de la materia **Programación de Dispositivos Móviles**.

## Descripción

Sistema multiplataforma que permite a los usuarios registrar solicitudes de recolección de materiales reciclables, adjuntar evidencias fotográficas, indicar su ubicación y consultar el estado de sus solicitudes.

Los operadores podrán administrar las solicitudes, actualizar su estado y registrar las recolecciones realizadas.

## Tecnologías utilizadas

- **Frontend:** Flutter y Dart.
- **Backend:** Node.js y Express.
- **Base de datos:** MySQL.
- **Comunicación:** API REST mediante HTTP y JSON.
- **Autenticación:** JSON Web Tokens (JWT).
- **Control de versiones:** Git y GitHub.
- **Despliegue del backend:** Railway.
- **Base de datos en producción:** MySQL alojado en Railway.
- **Comunicación en producción:** HTTPS.
- **Almacenamiento en producción:** Volúmenes persistentes de Railway.

## Estructura del proyecto

```text
Proyecto-Sistema05/
├── frontend/       # Aplicación Flutter
├── backend/        # Servidor Node.js y Express
│   ├── scripts/    # Scripts auxiliares
│   ├── src/
│   │   ├── config/       # Configuración de base de datos
│   │   ├── controllers/  # Controladores
│   │   ├── middlewares/  # Autenticación, roles y errores
│   │   ├── routes/       # Rutas de la API
│   │   ├── services/     # Lógica de negocio
│   │   ├── utils/        # Manejo de errores y registros seguros
│   │   └── app.js
│   ├── uploads/    # Archivos subidos
│   ├── server.js
│   ├── package.json
│   ├── package-lock.json
│   ├── README.md   # Documentación específica del backend
│   └── .env.example
├── database/
│   ├── schema.sql  # Creación de la base de datos y tablas
│   └── seed.sql    # Datos iniciales de prueba
├── docs/
│   ├── diagramas/      # Diagramas del sistema
│   └── api-contract.md # Contrato de comunicación de la API
├── .github/        # Plantillas de colaboración
├── .gitignore
└── README.md
```

## Requisitos previos

Para ejecutar el proyecto localmente se necesita:

- Flutter SDK.
- Node.js 24.
- MySQL.
- Git.
- Visual Studio Code u otro editor compatible.

## Instalación

### 1. Clonar el repositorio

```bash
git clone URL_DEL_REPOSITORIO
cd Proyecto-Sistema05
```

### 2. Configurar el frontend

```bash
cd frontend
flutter pub get
flutter run -d web-server --web-hostname localhost --web-port 8080
```

Abrir `http://localhost:8080` en Chrome. El origen debe estar autorizado en `CORS_ORIGIN`.

Para ejecutar en Android o Windows, seleccionar el dispositivo compatible mediante:

```bash
flutter devices
```

## Configuración de la conexión con el backend (Flutter)

La aplicación Flutter utiliza una URL base configurable para comunicarse con la API. La configuración se encuentra centralizada en `frontend/lib/core/api_config.dart`.

### URLs según el dispositivo

| Plataforma | URL base |
|---|---|
| Web (Chrome) | `http://localhost:3000/api` |
| Windows | `http://localhost:3000/api` |
| Emulador Android | `http://10.0.2.2:3000/api` |
| Celular físico | `http://IP_DE_LA_PC:3000/api` |

**Celular físico:** reemplazar `IP_DE_LA_PC` por la dirección IPv4 de la computadora donde se ejecuta el backend. Ambos dispositivos deben estar conectados a la misma red Wi-Fi. También es necesario permitir las conexiones al puerto 3000 en el firewall si corresponde.

### Configuración personalizada

La URL también puede modificarse al ejecutar Flutter, sin cambiar el código:

```bash
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api
```

Para Android físico, por ejemplo:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.100:3000/api
```

Reemplazar `192.168.1.100` por la IPv4 real de la computadora.

### Conexión con el backend en producción

El backend se encuentra desplegado en Railway y proporciona acceso a la API mediante HTTPS.

URL base de producción:

```text
https://proyecto-sistema05-production.up.railway.app/api
```

Para ejecutar Flutter utilizando el backend de producción:

```bash
flutter run --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

Para ejecutar Flutter Web desde un origen autorizado durante el desarrollo:

```bash
flutter run -d web-server --web-hostname localhost --web-port 8080 --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

La conexión con el backend de producción no requiere que los dispositivos se encuentren en la misma red local.

Los orígenes de Flutter Web deben estar autorizados mediante la variable CORS_ORIGIN del backend. El dominio definitivo de la aplicación web se incorporará cuando se complete su publicación.

### Requisitos de conexión

- El servidor backend debe estar ejecutándose.
- La API debe estar disponible en el puerto configurado mediante `PORT` (3000 por defecto).
- La ruta de verificación de conexión es `GET /api/health`.
- La ruta `GET /api/health/db` permite comprobar la conexión con MySQL.
- Si no se puede conectar al servidor, la aplicación muestra un mensaje de error en lugar de cerrarse.

### 3. Configurar el backend

Para consultar las instrucciones detalladas de instalación, configuración, inicialización de MySQL, variables de entorno, manejo de errores y recuperación del servicio, consultar la [documentación del backend](backend/README.md).

Desde la raíz del proyecto:

```bash
cd backend
npm install
```

Crear el archivo `.env` a partir de `.env.example` y configurar las variables correspondientes:

```env
PORT=3000
NODE_ENV=development
CORS_ORIGIN=http://localhost:8080,http://localhost:8081

DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=
DB_NAME=recoleccion_reciclables

DB_CONNECTION_LIMIT=10
DB_QUEUE_LIMIT=50
DB_CONNECT_TIMEOUT=5000
DB_MAX_IDLE=5
DB_IDLE_TIMEOUT=60000

JWT_SECRET=coloca_aqui_una_clave_segura
JWT_EXPIRES_IN=1d

UPLOADS_DIR=uploads
```

Se debe establecer una clave segura para `JWT_SECRET` y configurar los datos de acceso correspondientes a MySQL.

El pool de conexiones de MySQL permite configurar el número máximo de conexiones, el límite de peticiones en espera, el tiempo de establecimiento de conexión y la administración de conexiones inactivas.

Cuando MySQL no está disponible, las operaciones que dependen de la base de datos devuelven un código HTTP 503. El servidor permanece activo y recupera las conexiones al restablecerse MySQL, sin necesidad de reiniciar el backend.

Iniciar el servidor en modo desarrollo:

```bash
npm run dev
```

También se puede iniciar en modo normal:

```bash
npm start
```

El servidor escucha en `0.0.0.0` y utiliza el puerto configurado mediante `PORT`. La API estará disponible, de forma predeterminada, en:

`http://localhost:3000`

Rutas de verificación:

- `GET http://localhost:3000/api/health`
- `GET http://localhost:3000/api/health/db`

#### Acceso desde dispositivos en la red local

| Variable | Descripción |
|---|---|
| `PORT` | Puerto del servidor (3000 por defecto). |
| `NODE_ENV` | Entorno de ejecución. |
| `CORS_ORIGIN` | Orígenes web autorizados, separados por comas. |
| `UPLOADS_DIR` | Directorio de evidencias; las rutas relativas se resuelven desde `backend/`. |

1. Conectar los dispositivos a la misma red local de confianza.
2. Ejecutar `ipconfig` en la computadora que aloja el backend y obtener la IPv4 del adaptador Wi-Fi o Ethernet activo.
3. Si es necesario, permitir conexiones entrantes al puerto configurado en el firewall, únicamente para la red privada de confianza.
4. Iniciar el backend con `npm start` y utilizar la IPv4 de la computadora como dirección de la API, no `0.0.0.0` ni `localhost` desde otro dispositivo.

Ejemplo de URL base: `http://192.168.0.18:3000/api`. Sustituir la IP y el puerto por los correspondientes al entorno local.

Para probar Flutter Web desde la carpeta `frontend`:

```bash
flutter run -d web-server --web-hostname localhost --web-port 8080 --dart-define=API_BASE_URL=http://192.168.0.18:3000/api
```

Abrir `http://localhost:8080` en Chrome. Este origen debe estar incluido en `CORS_ORIGIN`. Si se sirve Flutter Web desde otro origen, agregar su esquema, host y puerto exactos a la lista y reiniciar el backend.

Para comprobar la conexión, realizar peticiones a `GET /api/health`, `GET /api/health/db` y `POST /api/auth/login` utilizando la IP y el puerto del servidor.

CORS proporciona permisos únicamente a los orígenes web autorizados. Los orígenes no autorizados no reciben el encabezado `Access-Control-Allow-Origin`; el navegador impide acceder a la respuesta. Postman y los clientes móviles nativos pueden realizar peticiones sin encabezado `Origin`. CORS no sustituye la autenticación JWT.

No incluir el archivo `.env`, contraseñas, tokens, secretos ni fotografías en GitHub. Si se cambia `UPLOADS_DIR`, mantener el nuevo directorio fuera del control de versiones y conservar los archivos existentes. La configuración HTTP está destinada a pruebas en una red local de confianza; en producción se debe utilizar HTTPS.

Se verificó el acceso mediante la IP local desde la computadora, la autenticación, CORS (incluida la petición preflight), la integración con Flutter Web y la carga y consulta de evidencias. La comprobación desde un dispositivo móvil físico permanece pendiente.

### 4. Configurar la base de datos

Los archivos de la base de datos se encuentran en `database/`.

- `schema.sql`: crea la base de datos `recoleccion_reciclables` y sus tablas.
- `seed.sql`: inserta datos iniciales y cuentas de prueba.

Para preparar la base de datos, ejecutar los scripts en este orden desde MySQL:

```sql
SOURCE ruta/al/proyecto/database/schema.sql;
SOURCE ruta/al/proyecto/database/seed.sql;
```

El esquema contiene las siguientes tablas:

| Tabla | Descripción |
|---|---|
| `usuarios` | Cuentas, hashes de contraseñas mediante bcrypt y roles. |
| `categorias` | Tipos de materiales reciclables. |
| `solicitudes` | Solicitudes de recolección, ubicación y estado. |
| `evidencias` | Archivos asociados a las solicitudes. |
| `historial` | Registro de acciones y cambios de estado. |

El archivo `seed.sql` incluye dos cuentas de prueba (usuario y operador), cuatro categorías de materiales y cuatro solicitudes de ejemplo.

### 5. Endpoints implementados

Entre los endpoints implementados del backend se encuentran los siguientes:

| Método | Ruta | Descripción | Acceso |
|---|---|---|---|
| GET | `/api/health` | Verificar el estado del servidor. | Público |
| GET | `/api/health/db` | Verificar la conexión con MySQL. | Público |
| POST | `/api/auth/registro` | Registrar un usuario. | Público |
| POST | `/api/auth/login` | Iniciar sesión y obtener un JWT. | Público |
| GET | `/api/auth/me` | Consultar los datos del usuario autenticado. | Autenticado |

La autenticación utiliza JWT mediante el encabezado:

```http
Authorization: Bearer TOKEN_JWT
```

El registro público asigna el rol `usuario`. Las cuentas de operador se preparan mediante el script de datos iniciales.

### 6. Documentación de la API

El archivo `docs/api-contract.md` contiene el contrato de comunicación entre Flutter y el backend.

En él se describen las rutas previstas para los módulos de:

- Autenticación y usuarios.
- Categorías de materiales.
- Solicitudes de recolección.
- Cambios de estado.
- Historial.
- Evidencias fotográficas.

**Importante:** el contrato define las especificaciones de comunicación del sistema. Para conocer las rutas disponibles actualmente, consultar las secciones de endpoints de este README y el código del backend.

## Organización del trabajo

El desarrollo se realiza mediante ramas independientes.

1. Crear un Issue para la actividad.
2. Crear una rama desde `main`.
3. Implementar y probar los cambios.
4. Realizar commits descriptivos.
5. Crear un Pull Request.
6. Solicitar revisión de otro integrante antes de integrar los cambios.

No se desarrolla directamente sobre `main`.

## Estado actual

El proyecto cuenta con la estructura principal del frontend, backend y base de datos.

- Aplicación Flutter con pantallas de autenticación, navegación y perfil.
- Preferencia de tema claro y oscuro con persistencia local.
- Servidor Node.js y Express configurado.
- Conexión con MySQL mediante un pool de conexiones.
- Esquema de base de datos con cinco tablas y relaciones.
- Datos iniciales de prueba para usuarios, categorías y solicitudes.
- Autenticación mediante registro, inicio de sesión y consulta del usuario actual.
- Middleware de autenticación, autorización por roles y manejo de errores.
- Contrato de API y documentación técnica.

El backend incluye los módulos de categorías, solicitudes, historial y evidencias. La integración de los recursos móviles continúa en desarrollo.

- Acceso al backend mediante red local, con puerto, orígenes CORS y almacenamiento de evidencias configurables.

- Pool de conexiones MySQL configurable, con límites de conexiones, peticiones en espera y tiempos de establecimiento de conexión.
- Manejo centralizado de errores de disponibilidad de MySQL mediante respuestas HTTP 503.
- Registros de errores controlados para evitar la exposición de contraseñas, tokens, secretos y detalles internos del servidor.
- Recuperación de las conexiones con MySQL sin necesidad de reiniciar el backend.
- Documentación específica del backend con instrucciones de instalación, configuración, inicialización de la base de datos y solución de problemas.

- Backend desplegado en Railway y disponible mediante un dominio público HTTPS.
- Base de datos MySQL centralizada en Railway.
- Conexión entre el backend y MySQL configurada mediante referencias internas de Railway.
- Volúmenes independientes para la base de datos y el almacenamiento de evidencias fotográficas.
- Variables de entorno de producción administradas desde Railway.
- Rutas auxiliares de desarrollo deshabilitadas en producción.

### Pruebas de robustez del backend

Se realizaron 24 pruebas funcionales mediante Postman y PowerShell, distribuidas en cuatro bloques:

| Bloque | Pruebas exitosas |
|---|---:|
| Funcionamiento normal | 6/6 |
| Manejo de errores y permisos | 6/6 |
| Indisponibilidad de MySQL | 6/6 |
| Recuperación del servicio | 6/6 |
| **Total** | **24/24** |

Se comprobó que el servidor permanece activo durante la interrupción de MySQL, devuelve respuestas HTTP 503 en las operaciones que requieren acceso a la base de datos y recupera su funcionamiento cuando MySQL vuelve a estar disponible.

También se verificó que el proceso del backend conserva el mismo PID durante la interrupción y recuperación, que las operaciones de escritura vuelven a funcionar y que los registros de errores no exponen información sensible durante las pruebas realizadas.

Las pruebas no incluyen escenarios de estrés o saturación del pool de conexiones.

### Pruebas iniciales del backend en producción

Se realizó el despliegue del backend en Railway y se verificó su funcionamiento mediante Postman y consultas a MySQL.

| Prueba | Resultado |
|---|---|
| Acceso público mediante HTTPS | Exitoso |
| Verificación de la conexión con MySQL | Exitoso |
| Rutas de desarrollo deshabilitadas | Exitoso |
| Registro de usuario | Exitoso |
| Verificación del usuario registrado en MySQL | Exitoso |
| Inicio de sesión y generación de JWT | Exitoso |
| Consulta de categorías | Exitoso |
| Consulta de solicitudes | Exitoso |
| **Total** | **8/8** |

Los resultados confirman el funcionamiento básico de la API en producción y la comunicación con la base de datos centralizada.

La validación de persistencia de fotografías después de un redespliegue, las pruebas integrales de la API, la revisión final de seguridad y la integración con las plataformas de Flutter se realizarán en las actividades correspondientes de la cuarta ronda.

Para consultar la configuración detallada del despliegue, revisar la [documentación del backend](backend/README.md).

## Categorías y evidencias fotográficas

### Endpoints de categorías

| Método | Ruta | Permisos |
|---|---|---|
| GET | `/api/categorias` | Usuario autenticado |
| GET | `/api/categorias/:id` | Usuario autenticado |
| POST | `/api/categorias` | Operador |
| PUT | `/api/categorias/:id` | Operador |

Los nombres de las categorías son obligatorios, admiten hasta 80 caracteres y no pueden estar duplicados.

### Endpoints de evidencias

| Método | Ruta |
|---|---|
| POST | `/api/solicitudes/:id/evidencias` |
| GET | `/api/solicitudes/:id/evidencias` |
| GET | `/api/evidencias/:id/archivo` |

### Carga de fotografías

- Formato de petición: `multipart/form-data`.
- Nombre del campo: `imagen`.
- Formatos permitidos: JPEG, PNG y WebP.
- Tamaño máximo: 5 MB.
- Una fotografía por petición.
- Validación mediante firmas binarias.
- Nombres únicos generados mediante UUID.
- Almacenamiento local configurable mediante `UPLOADS_DIR` (por defecto, `backend/uploads/`).
- Registro de metadatos en MySQL.

La carpeta de almacenamiento se crea automáticamente cuando es necesario. El directorio predeterminado está excluido del control de versiones mediante `.gitignore`.

Las fotografías no son públicas. Para consultarlas se requiere un token JWT y permisos sobre la solicitud correspondiente.

El propietario puede agregar evidencias únicamente cuando la solicitud está en estado `solicitada`. El operador puede agregar evidencias a solicitudes no canceladas.

### Pruebas realizadas

Se realizaron 15 comprobaciones de categorías y 36 comprobaciones de evidencias fotográficas mediante Postman, MySQL y el sistema de archivos.

Se verificaron las operaciones exitosas, validaciones, permisos por rol, formatos de imagen, tamaño máximo, protección de archivos y persistencia después de reiniciar el servidor.

## Seguridad del sistema

El backend incorpora las siguientes medidas de seguridad:

- Autenticación mediante JWT con algoritmo HS256 y expiración.
- Validación de identidad y roles contra la base de datos.
- Almacenamiento de contraseñas mediante bcrypt.
- Limitación de intentos de autenticación, registros y carga de evidencias.
- Encabezados HTTP de seguridad mediante Helmet.
- Configuración de CORS mediante orígenes autorizados.
- Acceso privado a las evidencias fotográficas.
- Validación del formato y tamaño de archivos.
- Manejo controlado de errores sin exposición de información interna.
- Conexión privada a MySQL en Railway mediante un usuario con privilegios mínimos.
- Deshabilitación de rutas y herramientas de prueba en producción.

Las credenciales se administran mediante variables de entorno y no deben incluirse en el repositorio.

## Integrantes

- Tania Paola Garcia Meza
- Lorenzo Antonio Pacheco Leyva
- Maria Fernanda Resendiz Mejia
- Miguel de Jesus Zavala Romo
