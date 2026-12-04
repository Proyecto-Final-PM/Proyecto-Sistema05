# Sistema de Recolección de Reciclables

Proyecto final de la materia **Programación de Dispositivos Móviles**.


## Entregables finales

### Documentación del proyecto

| Documento | Acceso |
|---|---|
| Manual de usuario | [Consultar PDF](docs/entregables/Manual-de-Usuario.pdf) |
| Reporte técnico final | [Consultar PDF](docs/entregables/Reporte-Tecnico-Final.pdf) |
| Presentación final | [Descargar presentación](docs/entregables/Presentacion-Final.pptx) |

### Acceso y descarga de las aplicaciones

| Plataforma | Formato | Acceso |
|---|---|---|
| Android | APK | [Descargar APK](https://github.com/Proyecto-Final-PM/Proyecto-Sistema05/releases/tag/v1.0.0) |
| Windows | ZIP | [Descargar aplicación ZIP](https://github.com/Proyecto-Final-PM/Proyecto-Sistema05/releases/tag/v1.0.0) |
| Web | Sitio web | [Abrir aplicación](https://proyecto-sistema05.onrender.com) |

### Instrucciones de instalación

- **Android:** descargar e instalar el archivo APK.
- **Windows:** descargar y extraer completamente el archivo ZIP y ejecutar la aplicación desde la carpeta extraída.
- **Web:** acceder directamente desde el navegador.

Las aplicaciones utilizan el backend y la base de datos centralizada desplegados en Railway, por lo que no requieren instalar Node.js ni MySQL localmente.



## 1. Descripción

Sistema multiplataforma que permite gestionar solicitudes de recolección de materiales reciclables mediante una aplicación desarrollada con Flutter, una API REST y una base de datos centralizada.

Los usuarios pueden registrar solicitudes, indicar la ubicación de los materiales, adjuntar evidencias fotográficas y consultar el estado e historial de sus solicitudes.

Los operadores pueden consultar las solicitudes registradas, organizar su atención, actualizar su estado, administrar las categorías de materiales y registrar las cantidades recolectadas.

El sistema está diseñado para funcionar en Android, Web y Windows, compartiendo la información mediante un backend centralizado desplegado en Railway.

## 2. Acceso al sistema

| Servicio | Plataforma | Dirección |
|---|---|---|
| Aplicación Web | Render | https://proyecto-sistema05.onrender.com |
| API REST | Railway | https://proyecto-sistema05-production.up.railway.app/api |
| Estado del backend | Railway | https://proyecto-sistema05-production.up.railway.app/api/health |
| Estado de MySQL | Railway | https://proyecto-sistema05-production.up.railway.app/api/health/db |


La dirección base de la API REST se utiliza para realizar peticiones HTTP y no corresponde a una página web de navegación.

Las aplicaciones Android, Web y Windows utilizan la misma API de producción cuando se configuran con su URL base HTTPS.

La base de datos no se encuentra expuesta directamente a los clientes. Todas las operaciones se realizan mediante la API REST.

## 3. Funcionalidades principales

### Usuario

- Registro e inicio de sesión.
- Consulta de información del perfil.
- Creación de solicitudes de recolección.
- Selección de categorías de materiales.
- Registro de ubicación geográfica.
- Carga y consulta de evidencias fotográficas.
- Consulta, búsqueda y filtrado de solicitudes propias.
- Modificación y cancelación de solicitudes permitidas.
- Consulta del estado e historial de solicitudes.

### Operador

- Inicio de sesión con permisos de operador.
- Consulta de todas las solicitudes.
- Búsqueda y filtrado de solicitudes.
- Administración de categorías mediante la API.
- Actualización del estado de las solicitudes.
- Registro de cantidades recolectadas.
- Registro y consulta de evidencias mediante la API.
- Consulta del historial de operaciones.

### Recursos de la aplicación

- Captura y selección de fotografías.
- Geolocalización.
- Administración de permisos del dispositivo.
- Gestos y animaciones.
- Uso del acelerómetro en dispositivos compatibles.
- Diseño adaptable a diferentes tamaños de pantalla.
- Tema claro y oscuro.
- Persistencia local de preferencias.
- Consulta de información previamente almacenada sin conexión.
- Restricción de operaciones de escritura cuando no existe conexión.

La disponibilidad de los recursos nativos depende de la plataforma utilizada.

## 4. Reglas de negocio

Las solicitudes siguen el siguiente flujo de estados:

```text
solicitada → aceptada → en_recoleccion → finalizada
```

- Una solicitud pertenece al usuario que la registra.
- Los usuarios únicamente pueden consultar sus propias solicitudes.
- Los operadores pueden consultar todas las solicitudes.
- Las solicitudes solo pueden modificarse o cancelarse por su propietario mientras permanezcan en estado solicitada y no estén canceladas.
- La cancelación se registra mediante el campo cancelada, sin eliminar la solicitud ni modificar su estado original.
- Las solicitudes canceladas no pueden modificarse ni avanzar de estado.
- Una solicitud no puede finalizarse si no se registra una cantidad recolectada mayor que cero.
- La cantidad recolectada se expresa en kilogramos.
- Los cambios relevantes quedan registrados en el historial.
- Las evidencias fotográficas requieren autenticación y permisos de acceso.
- Las nuevas evidencias se agregan sin eliminar las fotografías anteriores.
- La incorporación de evidencias fotográficas es opcional tanto al crear como al editar una solicitud.


## 5. Tecnologías utilizadas

| Tecnología | Función |
|---|---|
| Flutter | Desarrollo multiplataforma |
| Dart | Lenguaje del frontend |
| Node.js 24 | Entorno de ejecución del backend |
| Express 5 | Desarrollo de la API REST |
| MySQL 8 | Base de datos relacional |
| mysql2 | Conexión y administración del pool de MySQL |
| JSON Web Tokens | Autenticación |
| bcryptjs | Protección de contraseñas |
| express-validator | Validación de datos |
| Multer | Recepción de evidencias fotográficas |
| Helmet | Encabezados HTTP de seguridad |
| express-rate-limit | Limitación de peticiones |
| dotenv | Configuración mediante variables de entorno |
| CORS | Control de acceso desde orígenes web |
| Railway | Despliegue del backend y MySQL |
| Render | Publicación de Flutter Web |
| Git y GitHub | Control de versiones y colaboración |
| Postman | Pruebas funcionales de la API |

## 6. Arquitectura del sistema

El sistema utiliza una arquitectura cliente-servidor con una API REST como intermediaria entre las aplicaciones Flutter y los recursos de almacenamiento.

```mermaid
flowchart TD
    A[Flutter Android]
    B[Flutter Web - Render]
    C[Flutter Windows]

    A -->|HTTPS / JSON| D
    B -->|HTTPS / JSON| D
    C -->|HTTPS / JSON| D

    subgraph Railway
        D[API REST - Node.js y Express]
        E[(MySQL)]
        F[Volumen de evidencias]
        G[Volumen de MySQL]

        D -->|Conexion privada| E
        D -->|Archivos fotograficos| F
        E --> G
    end
```

### Frontend

Las aplicaciones Flutter proporcionan las interfaces de usuario y operador, administran la sesión, validan los formularios, utilizan los recursos disponibles del dispositivo y realizan peticiones a la API.

### Backend

El backend procesa las peticiones HTTP, valida los datos, verifica la identidad y los permisos del usuario, aplica las reglas de negocio y administra las operaciones sobre MySQL y las evidencias fotográficas.

Su organización interna se divide en rutas, middlewares, controladores, servicios, configuración y utilidades.

### Base de datos

MySQL centraliza los registros de usuarios, categorías, solicitudes, historial y evidencias.

### Almacenamiento de evidencias

Las fotografías se almacenan como archivos independientes. MySQL conserva sus metadatos y las relaciones con las solicitudes correspondientes.

En producción, las fotografías se almacenan en un volumen persistente de Railway.

## 7. Estructura del proyecto

```text
Proyecto-Sistema05/
├── frontend/
├── backend/
│   ├── scripts/
│   ├── src/
│   │   ├── config/
│   │   ├── controllers/
│   │   ├── middlewares/
│   │   ├── routes/
│   │   ├── services/
│   │   ├── utils/
│   │   └── app.js
│   ├── uploads/
│   ├── server.js
│   ├── package.json
│   ├── package-lock.json
│   ├── .env.example
│   └── README.md
├── database/
│   ├── schema.sql
│   └── seed.sql
├── docs/
│   ├── diagramas/
│   ├── evidencias/
│   └── api-contract.md
│   ├── entregables/
│   │   ├── Manual-de-Usuario.pdf
│   │   ├── Reporte-Tecnico-Final.pdf
│   │   └── Presentacion-Final.pptx
│   ├── frontend.md
│   └── api-contract.md
├── .github/
├── .gitignore
└── README.md
```

| Directorio | Responsabilidad |
|---|---|
| frontend | Aplicación Flutter |
| backend | API REST y lógica de negocio |
| database | Esquema y datos iniciales |
| docs | Documentación técnica |
| .github | Configuración y plantillas de colaboración |

## 8. Requisitos previos

Para ejecutar el sistema localmente se requiere:

- Git.
- Flutter SDK.
- Node.js 24 y npm.
- MySQL Server 8.
- Un editor de código.
- Chrome para la ejecución Web.
- Android SDK para la ejecución en Android.
- Visual Studio con herramientas de desarrollo de escritorio con C++ para Windows.

Postman es opcional y se utiliza para realizar pruebas de la API.

No es necesario instalar Docker ni XAMPP para ejecutar el backend localmente.

## 9. Instalación y ejecución local

### 9.1. Clonar el repositorio

```bash
git clone https://github.com/Proyecto-Final-PM/Proyecto-Sistema05.git
cd Proyecto-Sistema05
```

### 9.2. Preparar la base de datos

Iniciar el servicio de MySQL y ejecutar los archivos:

1. database/schema.sql
2. database/seed.sql

Desde el cliente de MySQL:

```sql
SOURCE ruta/al/proyecto/database/schema.sql;
SOURCE ruta/al/proyecto/database/seed.sql;
```

Reemplazar las rutas por la ubicación real del repositorio.

El esquema crea la base de datos recoleccion_reciclables y las tablas correspondientes.

El archivo seed.sql proporciona datos iniciales de desarrollo. No debe ejecutarse sobre la base de datos de producción.

### 9.3. Configurar el backend

Desde la raíz del repositorio:

```bash
cd backend
npm ci
```

Crear el archivo .env a partir de .env.example.

En PowerShell:

```powershell
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
}
```

Configurar las variables correspondientes a la instalación local de MySQL.

Ejemplo:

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

JWT_SECRET=
JWT_EXPIRES_IN=1d

UPLOADS_DIR=uploads
RATE_LIMIT_RAILWAY=false
```

Los campos DB_PASSWORD y JWT_SECRET deben configurarse con los valores correspondientes al entorno local.

Para generar una clave JWT aleatoria:

```bash
node -e "console.log(require('crypto').randomBytes(64).toString('hex'))"
```

Guardar el resultado en JWT_SECRET sin compartirlo ni incorporarlo al repositorio.

### 9.4. Iniciar el backend

Modo desarrollo:

```bash
npm run dev
```

Modo normal:

```bash
npm start
```

El servidor escucha en 0.0.0.0 y utiliza el puerto definido mediante PORT.

URL base local:

```text
http://localhost:3000/api
```

Verificar el funcionamiento mediante:

- http://localhost:3000/api/health
- http://localhost:3000/api/health/db

Ambas rutas deben responder con HTTP 200 cuando el servidor y MySQL estén disponibles.

Consultar la [documentación del backend](backend/README.md) para obtener instrucciones detalladas.

### 9.5. Configurar Flutter

Desde la raíz del repositorio:

```bash
cd frontend
flutter pub get
flutter devices
```

Ejecutar Flutter Web:

```bash
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=http://localhost:3000/api
```

Ejecutar Flutter en Windows:

```bash
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000/api
```

Ejecutar Flutter en Android:

```bash
flutter run -d ID_DISPOSITIVO --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

El último ejemplo corresponde a un emulador Android. Para un dispositivo físico debe utilizarse la dirección IPv4 de la computadora que ejecuta el backend.

## 10. Configuración de la comunicación

La URL base de la API puede establecerse mediante API_BASE_URL sin modificar el código fuente de Flutter.

### 10.1. Entorno local

| Plataforma | URL base |
|---|---|
| Flutter Web | http://localhost:3000/api |
| Windows | http://localhost:3000/api |
| Emulador Android | http://10.0.2.2:3000/api |
| Dispositivo físico | http://IP_DE_LA_PC:3000/api |

Para utilizar un dispositivo físico:

1. Conectar la computadora y el dispositivo a la misma red local de confianza.
2. Ejecutar ipconfig para obtener la dirección IPv4 de la computadora.
3. Iniciar el backend.
4. Permitir el acceso al puerto correspondiente en el firewall, si es necesario.
5. Configurar API_BASE_URL con la dirección obtenida.

Los orígenes utilizados por Flutter Web deben estar incluidos en CORS_ORIGIN.

### 10.2. Entorno de producción

Todas las plataformas utilizan la siguiente URL base:

```text
https://proyecto-sistema05-production.up.railway.app/api
```

Para ejecutar Flutter utilizando el backend de producción:

```bash
flutter run --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

Para ejecutar Flutter Web desde un origen local autorizado:

```bash
flutter run -d chrome --web-port=8080 --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

La conexión con el backend de producción no requiere que los dispositivos se encuentren en la misma red local.

## 11. Compilación de las aplicaciones

Los siguientes comandos permiten generar compilaciones utilizando la API de producción.

### Android

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

### Web

```bash
flutter build web --release --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

### Windows

```bash
flutter build windows --release --dart-define=API_BASE_URL=https://proyecto-sistema05-production.up.railway.app/api
```

Las compilaciones deben verificarse en sus plataformas correspondientes antes de distribuirse.

## 12. Base de datos

El sistema utiliza la base de datos recoleccion_reciclables.

| Tabla | Descripción |
|---|---|
| usuarios | Cuentas, hashes de contraseñas y roles |
| categorias | Clasificación de materiales reciclables |
| solicitudes | Solicitudes, ubicación, estado y cantidad recolectada |
| historial | Registro de acciones y cambios de estado |
| evidencias | Metadatos de fotografías asociadas a las solicitudes |

Las relaciones y restricciones se encuentran definidas en database/schema.sql.

En producción, MySQL se encuentra alojado en Railway y utiliza almacenamiento persistente.

El backend accede a MySQL mediante una conexión privada y una cuenta con privilegios restringidos.

## 13. API REST

La API proporciona 19 endpoints funcionales.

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

Las operaciones están sujetas a las validaciones y reglas de negocio correspondientes.

Los endpoints protegidos requieren el encabezado:

```http
Authorization: Bearer TOKEN_JWT
```

Para consultar los parámetros, estructuras JSON, permisos, respuestas y errores de cada endpoint, revisar el [contrato de la API REST](docs/api-contract.md).

## 14. Autenticación y seguridad

El sistema utiliza autenticación mediante JSON Web Tokens.

El registro público asigna exclusivamente el rol usuario. Las cuentas de operador se administran de forma controlada.

El backend incorpora las siguientes medidas:

- Contraseñas almacenadas mediante hashes bcrypt.
- Tokens JWT firmados mediante HS256.
- Expiración de tokens configurable.
- Validación de identidad y rol vigente contra MySQL.
- Autorización por roles y propiedad de las solicitudes.
- Encabezados HTTP de seguridad mediante Helmet.
- Restricción de orígenes web mediante CORS.
- Limitación de peticiones mediante express-rate-limit.
- Validación de datos y archivos recibidos.
- Acceso privado a evidencias fotográficas.
- Manejo centralizado de errores.
- Deshabilitación de rutas de prueba en producción.
- Conexión HTTPS en producción.
- Cuenta MySQL con privilegios mínimos.

### Límites de peticiones

| Operación | Límite | Periodo |
|---|---|---|
| Inicio de sesión | 10 intentos fallidos por IP | 15 minutos |
| Registro | 5 peticiones por IP | 60 minutos |
| Carga de evidencias | 20 peticiones por usuario | 15 minutos |

Al superar los límites establecidos, la API responde con HTTP 429.

Los contadores se almacenan en memoria y se reinician cuando se reinicia el backend.

Las credenciales, contraseñas y claves secretas se administran mediante variables de entorno y no deben incluirse en GitHub.

## 15. Evidencias fotográficas

Las fotografías se reciben mediante multipart/form-data utilizando el campo imagen.

Características:

- Una fotografía por petición.
- Formatos JPEG, PNG y WebP.
- Tamaño máximo de 5 MB.
- Validación mediante firmas binarias.
- Nombres únicos generados mediante UUID.
- Registro de metadatos en MySQL.
- Acceso protegido mediante JWT.
- Conservación de las evidencias previamente registradas.

El propietario puede agregar evidencias mientras su solicitud permanezca en estado solicitada y no esté cancelada.

El operador puede agregar evidencias a solicitudes no canceladas.

El almacenamiento depende del entorno:

| Entorno | Directorio |
|---|---|
| Desarrollo local | backend/uploads |
| Producción | /data/uploads |

En producción, el directorio se encuentra dentro de un volumen persistente de Railway.

Los archivos no se publican directamente. Su consulta se realiza mediante un endpoint autenticado que verifica los permisos correspondientes.

## 16. Funcionamiento sin conexión

La aplicación Flutter permite consultar información previamente almacenada cuando no existe conexión con el backend.

El almacenamiento local contempla información como solicitudes, categorías, historial y metadatos de evidencias.

Las fotografías no se consideran disponibles sin conexión únicamente por contar con sus metadatos almacenados.

Las operaciones de escritura requieren conexión con el backend. La aplicación restringe dichas operaciones cuando identifica una indisponibilidad del servicio.

Cuando una operación tiene un resultado incierto, debe verificarse la información registrada antes de autorizar un nuevo intento, evitando reenvíos automáticos que puedan generar duplicados.

MySQL continúa siendo la fuente central de información del sistema.

## 17. Despliegue en producción

### Backend y base de datos

El backend se encuentra desplegado en Railway mediante un servicio conectado al repositorio de GitHub.

Configuración general:

| Parámetro | Configuración |
|---|---|
| Rama de despliegue | main |
| Directorio raíz | /backend |
| Comando de inicio | npm start |
| Entorno | production |
| Puerto | Proporcionado por Railway |
| Healthcheck | /api/health |
| Base de datos | MySQL en Railway |
| Conexión a MySQL | Red privada |
| Volumen de evidencias | /data |
| Directorio de evidencias | /data/uploads |

Las variables de entorno se administran desde Railway.

El backend y MySQL utilizan volúmenes independientes para conservar sus respectivos datos.

### Flutter Web

La aplicación Web se encuentra publicada en Render:

https://proyecto-sistema05.onrender.com

Este origen se encuentra autorizado en la configuración CORS del backend.

Los clientes Web, Android y Windows utilizan la API centralizada mediante HTTPS cuando se configuran para producción.

Para consultar el procedimiento detallado de configuración y despliegue, revisar la [documentación del backend](backend/README.md).

## 18. Pruebas realizadas

Durante el desarrollo se realizaron pruebas funcionales, de seguridad, disponibilidad, recuperación e integración mediante Postman, PowerShell, consultas a MySQL y la aplicación Flutter.

### Pruebas del backend

| Bloque | Resultado reportado |
|---|---|
| Categorías | 15 comprobaciones realizadas |
| Evidencias fotográficas | 36 comprobaciones realizadas |
| Robustez y recuperación | 24/24 aprobadas |
| Despliegue inicial en Railway | 8/8 aprobadas |
| Seguridad y configuración final | 94 comprobaciones aprobadas |
| Pruebas integrales de producción | 8/8 grupos aprobados |

Las cifras corresponden a diferentes etapas del desarrollo y pueden incluir comprobaciones repetidas. No representan un conjunto único de pruebas automatizadas.

### Pruebas de robustez

| Bloque | Resultado |
|---|---|
| Funcionamiento normal | 6/6 |
| Manejo de errores y permisos | 6/6 |
| Indisponibilidad de MySQL | 6/6 |
| Recuperación del servicio | 6/6 |
| Total | 24/24 |

Se comprobó que el backend permanece activo durante una interrupción de MySQL, devuelve HTTP 503 en las operaciones dependientes de la base de datos y recupera su funcionamiento cuando se restablece el servicio.

### Pruebas integrales en producción

| Grupo | Resultado |
|---|---|
| Autenticación | Aprobado |
| Protección de solicitudes ajenas | Aprobado |
| Creación de categorías | Aprobado |
| Consulta de solicitudes canceladas | Aprobado |
| Rechazo de cantidades recolectadas inválidas | Aprobado |
| Finalización e historial | Aprobado |
| Carga de evidencias como operador | Aprobado |
| Consulta de evidencias y archivos | Aprobado |

### Pruebas de Flutter

Desde el directorio frontend:

```bash
flutter analyze
flutter test
```

Resultado final de las pruebas automatizadas:

| Prueba | Resultado |
|---|---|
| Pruebas automatizadas de Flutter | 217/217 aprobadas |

Las pruebas abarcan autenticación, manejo de estado, formularios, administración, modelos, persistencia local y conectividad.

Las pruebas específicas de Android, Web y Windows se documentan mediante las evidencias correspondientes a cada plataforma.

### Alcance de las pruebas

Las comprobaciones realizadas permiten verificar las funcionalidades y reglas de negocio evaluadas.

No constituyen una auditoría exhaustiva de seguridad ni incluyen pruebas de estrés, saturación del pool o escalamiento distribuido.

## 19. Organización del trabajo

El desarrollo del proyecto se realizó mediante Git y GitHub.

Flujo de trabajo:

1. Creación de Issues.
2. Asignación de actividades.
3. Creación de ramas independientes.
4. Implementación y pruebas.
5. Commits descriptivos.
6. Creación de Pull Requests.
7. Revisión por otro integrante.
8. Integración de cambios en main.

Las actividades se organizaron mediante rondas de desarrollo y milestones.

## 20. Documentación técnica

| Documento | Contenido |
|---|---|
| [README del backend](backend/README.md) | Instalación, arquitectura, configuración, seguridad, despliegue y pruebas |
| [Contrato de la API REST](docs/api-contract.md) | Endpoints, parámetros, respuestas y reglas de comunicación |
| [Esquema de MySQL](database/schema.sql) | Definición de tablas, relaciones y restricciones |
| [Datos iniciales](database/seed.sql) | Datos de prueba para desarrollo |
| [Documentación técnica del frontend](docs/frontend.md) | Arquitectura, configuración, sesión, caché, recursos del dispositivo, compilación y pruebas |

## 21. Integrantes

- Tania Paola Garcia Meza
- Lorenzo Antonio Pacheco Leyva
- Maria Fernanda Resendiz Mejia
- Miguel de Jesus Zavala Romo
