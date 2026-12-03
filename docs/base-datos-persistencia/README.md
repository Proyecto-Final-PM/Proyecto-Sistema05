# Base de datos y persistencia de información

## 1. Objetivo

Documentar el diseño de la base de datos, las relaciones entre sus entidades, las restricciones de integridad y los mecanismos utilizados para conservar la información y las evidencias fotográficas.

Este documento complementa el README principal y la documentación técnica del backend. Su propósito es concentrar los aspectos relacionados con la estructura y persistencia de los datos.

## 2. Arquitectura de persistencia

El sistema utiliza una arquitectura en la que Flutter se comunica con un backend mediante una API REST. El backend administra las operaciones y establece la conexión con MySQL.

La persistencia se divide en dos componentes:

- **Base de datos MySQL:** almacena usuarios, categorías, solicitudes, metadatos de evidencias e historial.
- **Sistema de archivos:** almacena las fotografías asociadas a las solicitudes.

Los metadatos de cada fotografía se registran en MySQL, mientras que el archivo físico se conserva en un directorio de almacenamiento independiente.

En producción, ambos componentes utilizan volúmenes persistentes separados.

## 3. Modelo relacional

La base de datos se denomina `recoleccion_reciclables`.

El esquema está definido en:

- `database/schema.sql`
- `database/seed.sql`

El sistema contiene cinco tablas principales:

| Tabla | Responsabilidad |
|---|---|
| `usuarios` | Almacena cuentas, hashes de contraseñas y roles. |
| `categorias` | Clasifica los materiales reciclables. |
| `solicitudes` | Registra solicitudes, ubicación, descripción y estado. |
| `evidencias` | Conserva los metadatos de las fotografías. |
| `historial` | Registra las acciones realizadas sobre las solicitudes. |

### 3.1. Relaciones entre entidades

Las relaciones principales son:

- Un usuario puede registrar múltiples solicitudes.
- Cada solicitud pertenece a un usuario.
- Una categoría puede estar asociada a múltiples solicitudes.
- Cada solicitud pertenece a una categoría.
- Una solicitud puede tener múltiples evidencias.
- Cada evidencia pertenece a una solicitud y registra al usuario asociado.
- Una solicitud puede tener múltiples registros de historial.
- Cada registro de historial está asociado a una solicitud y a un usuario.

Las relaciones se implementan mediante claves foráneas.

El diagrama entidad-relación se encuentra en:

`docs/diagramas/ModeloEntidadRelacion.drawio.png`

## 4. Diccionario de datos

Las siguientes estructuras corresponden a la definición de `database/schema.sql`.

### 4.1. Tabla `usuarios`

Almacena las cuentas utilizadas para acceder al sistema.

| Campo | Tipo | Características |
|---|---|---|
| id | INT | Clave primaria, autoincremental. |
| nombre | VARCHAR(100) | Obligatorio. |
| correo | VARCHAR(150) | Obligatorio y único. |
| password_hash | VARCHAR(255) | Obligatorio. |
| rol | ENUM | `usuario` u `operador`; valor predeterminado `usuario`. |

Las contraseñas se almacenan mediante hashes, no como texto plano.

### 4.2. Tabla `categorias`

Contiene los tipos de materiales reciclables.

| Campo | Tipo | Características |
|---|---|---|
| id | INT | Clave primaria, autoincremental. |
| nombre | VARCHAR(80) | Obligatorio y único. |

Las categorías iniciales contemplan plástico, papel, vidrio y metal.

### 4.3. Tabla `solicitudes`

Almacena la información de las solicitudes de recolección.

| Campo | Tipo | Características |
|---|---|---|
| id | INT | Clave primaria, autoincremental. |
| usuario_id | INT | Clave foránea hacia `usuarios`. |
| categoria_id | INT | Clave foránea hacia `categorias`. |
| descripcion | TEXT | Obligatorio. |
| direccion | VARCHAR(255) | Obligatorio. |
| latitud | DECIMAL(10,7) | Obligatorio. |
| longitud | DECIMAL(10,7) | Obligatorio. |
| estado | ENUM | Estado de la solicitud. |
| cancelada | BOOLEAN | Obligatorio; predeterminado `FALSE`. |
| cantidad_recolectada | DECIMAL(10,2) | Permite valores nulos. |
| fecha_creacion | DATETIME | Obligatorio; valor predeterminado `CURRENT_TIMESTAMP`. |

Los estados definidos son:

- `solicitada`
- `aceptada`
- `en_recoleccion`
- `finalizada`

El estado inicial es `solicitada`.

La cancelación se representa mediante el campo independiente `cancelada`. Esto permite conservar el registro de la solicitud en lugar de eliminarlo.

### 4.4. Tabla `evidencias`

Almacena los metadatos de las fotografías asociadas a las solicitudes.

| Campo | Tipo | Características |
|---|---|---|
| id | INT | Clave primaria, autoincremental. |
| solicitud_id | INT | Clave foránea hacia `solicitudes`. |
| usuario_id | INT | Clave foránea hacia `usuarios`. |
| nombre_archivo | VARCHAR(255) | Obligatorio. |
| fecha_subida | DATETIME | Obligatorio; valor predeterminado `CURRENT_TIMESTAMP`. |

El archivo físico no se almacena directamente en esta tabla. Se conserva en el sistema de archivos y se identifica mediante su nombre único.

### 4.5. Tabla `historial`

Registra las acciones realizadas sobre las solicitudes.

| Campo | Tipo | Características |
|---|---|---|
| id | INT | Clave primaria, autoincremental. |
| solicitud_id | INT | Clave foránea hacia `solicitudes`. |
| usuario_id | INT | Clave foránea hacia `usuarios`. |
| accion | ENUM | Tipo de acción registrada. |
| estado_anterior | ENUM | Estado previo; permite valores nulos. |
| estado_nuevo | ENUM | Estado nuevo; permite valores nulos. |
| fecha_cambio | DATETIME | Obligatorio; valor predeterminado `CURRENT_TIMESTAMP`. |

Las acciones contempladas son:

- `creacion`
- `modificacion`
- `cambio_estado`
- `cancelacion`

El historial permite consultar los cambios realizados sobre una solicitud.

## 5. Integridad y restricciones de la base de datos

El esquema incorpora restricciones para mantener la consistencia de la información.

### 5.1. Claves primarias

Todas las tablas utilizan un identificador `id` como clave primaria autoincremental.

### 5.2. Claves foráneas

Las relaciones utilizan restricciones `FOREIGN KEY`.

Las claves foráneas establecen:

- `ON UPDATE CASCADE`
- `ON DELETE RESTRICT`

Esto permite propagar actualizaciones de identificadores relacionados y evita eliminar registros que todavía están siendo referenciados.

### 5.3. Restricciones de dominio

La tabla `solicitudes` contiene las siguientes validaciones:

| Restricción | Regla |
|---|---|
| `chk_solicitudes_latitud` | La latitud debe encontrarse entre -90 y 90. |
| `chk_solicitudes_longitud` | La longitud debe encontrarse entre -180 y 180. |
| `chk_solicitudes_cantidad` | La cantidad recolectada debe ser positiva cuando no sea nula. |
| `chk_solicitudes_finalizada` | Una solicitud finalizada debe tener una cantidad recolectada registrada. |

También se utilizan tipos `ENUM` para restringir los valores permitidos en roles, estados y acciones.

### 5.4. Características del motor

La base de datos utiliza:

- Motor de almacenamiento `InnoDB`.
- Juego de caracteres `utf8mb4`.
- Intercalación `utf8mb4_unicode_ci`.

Estas características permiten trabajar con relaciones, transacciones y caracteres Unicode.

## 6. Inicialización de la base de datos

Los scripts de inicialización se encuentran en el directorio `database`.

| Archivo | Función |
|---|---|
| `schema.sql` | Crea la base de datos, tablas, relaciones y restricciones. |
| `seed.sql` | Inserta los datos iniciales de prueba. |

El procedimiento general consiste en:

1. Iniciar el servicio MySQL.
2. Acceder mediante un cliente de MySQL.
3. Ejecutar `schema.sql`.
4. Ejecutar `seed.sql`.
5. Verificar la creación de las tablas y los registros iniciales.

Para comprobar las tablas:

```sql
USE recoleccion_reciclables;

SHOW TABLES;
```

Para consultar los datos iniciales:

```sql
SELECT id, nombre, correo, rol
FROM usuarios;

SELECT id, nombre
FROM categorias;

SELECT id, usuario_id, categoria_id, estado, cancelada
FROM solicitudes;
```

Una inicialización con los datos de prueba contempla:

- Dos usuarios de prueba.
- Cuatro categorías.
- Cuatro solicitudes de ejemplo.

**Importante:** `seed.sql` está destinado a la inicialización y pruebas. No debe ejecutarse sobre una base de datos de producción activa sin revisar previamente sus efectos, ya que puede actualizar información de las cuentas de prueba.

## 7. Conexión y administración del pool

La conexión con MySQL está centralizada en:

`backend/src/config/db.js`

Se utiliza `mysql2/promise` para administrar las conexiones mediante un pool.

El pool permite reutilizar conexiones y controlar la cantidad de conexiones simultáneas y operaciones pendientes.

### 7.1. Parámetros principales

| Variable | Valor predeterminado |
|---|---:|
| `DB_CONNECTION_LIMIT` | 10 |
| `DB_QUEUE_LIMIT` | 50 |
| `DB_CONNECT_TIMEOUT` | 5000 ms |
| `DB_MAX_IDLE` | 5 |
| `DB_IDLE_TIMEOUT` | 60000 ms |

Los parámetros permiten ajustar el comportamiento del pool según las necesidades del entorno.

### 7.2. Variables de conexión

La configuración se realiza mediante variables de entorno:

| Variable | Descripción |
|---|---|
| `DB_HOST` | Dirección del servidor MySQL. |
| `DB_PORT` | Puerto de conexión. |
| `DB_USER` | Usuario de conexión. |
| `DB_PASSWORD` | Contraseña de conexión. |
| `DB_NAME` | Nombre de la base de datos. |

Los valores dependen del entorno de ejecución. No deben incluirse contraseñas ni secretos reales en el repositorio.

En producción se utiliza una cuenta exclusiva para el backend, distinta de la cuenta administrativa de MySQL.

## 8. Transacciones y consistencia

Las operaciones que necesitan mantener consistencia entre varias consultas utilizan transacciones.

El procedimiento general contempla:

1. Obtener una conexión del pool.
2. Iniciar la transacción.
3. Ejecutar las operaciones correspondientes.
4. Confirmar mediante `COMMIT`.
5. Intentar `ROLLBACK` si ocurre un error.
6. Liberar la conexión mediante `release()`.

Las operaciones de solicitudes utilizan transacciones para mantener la consistencia entre los cambios realizados y sus registros de historial.

### 8.1. Transacciones y fotografías

La carga de evidencias combina operaciones sobre MySQL y el sistema de archivos.

Si ocurre un error, el backend intenta revertir la transacción y eliminar el archivo generado.

Sin embargo, MySQL y el sistema de archivos son recursos independientes. Por lo tanto, este mecanismo de compensación no constituye una transacción distribuida completamente atómica.

## 9. Almacenamiento de evidencias fotográficas

Las fotografías se reciben mediante solicitudes `multipart/form-data`.

Endpoint de carga:

```http
POST /api/solicitudes/:id/evidencias
```

El campo requerido es `imagen`.

### 9.1. Validaciones

Las características documentadas son:

- Una fotografía por petición.
- Tamaño máximo de 5 MB.
- Formatos JPEG, PNG y WebP.
- Validación mediante firmas binarias.
- Rechazo de campos multipart adicionales.
- Nombres únicos generados mediante UUID.
- Registro de metadatos en MySQL.

La validación de firmas binarias identifica los formatos admitidos, pero no constituye un análisis exhaustivo de seguridad del contenido.

### 9.2. Directorios de almacenamiento

| Entorno | Directorio |
|---|---|
| Desarrollo local | `backend/uploads` |
| Producción | `/data/uploads` |

El directorio se configura mediante `UPLOADS_DIR`.

El backend crea el directorio cuando resulta necesario.

### 9.3. Consulta y descarga

Los endpoints disponibles son:

```http
GET /api/solicitudes/:id/evidencias
GET /api/evidencias/:id/archivo
```

Ambas operaciones requieren autenticación mediante JWT y permisos sobre la solicitud correspondiente.

Las fotografías no se exponen mediante un directorio público de archivos estáticos.

### 9.4. Reglas de negocio

El propietario puede agregar evidencias cuando su solicitud permanece en estado `solicitada` y no está cancelada.

El operador puede agregar evidencias a solicitudes no canceladas.

La carga de una nueva fotografía no reemplaza ni elimina las anteriores. No existe un endpoint para eliminar o reemplazar evidencias individuales.

Cuando Flutter registra una solicitud y posteriormente carga una fotografía, se realizan dos peticiones independientes. Si falla la carga, la solicitud previamente creada puede permanecer registrada.

Para reintentar la carga, el cliente debe conservar y reutilizar el identificador de la solicitud.

## 10. Persistencia en producción

La infraestructura de producción se encuentra desplegada en Railway.

Está compuesta por:

- Un servicio backend Node.js.
- Un servicio MySQL.
- Un volumen persistente para MySQL.
- Un volumen independiente para las fotografías.
- Una red privada para la comunicación entre servicios.
- Un dominio público HTTPS para la API.

Flutter Web se publica de manera independiente en Render.

### 10.1. Volumen de MySQL

MySQL utiliza un volumen persistente propio para conservar la información de la base de datos.

### 10.2. Volumen del backend

La configuración documentada para las fotografías es:

| Parámetro | Valor |
|---|---|
| Volumen | `proyecto-sistema05-volume` |
| Punto de montaje | `/data` |
| Directorio de fotografías | `/data/uploads` |

La separación de volúmenes permite conservar los datos de MySQL y los archivos fotográficos independientemente de los archivos temporales del contenedor del backend.

La persistencia depende de mantener correctamente asociados los volúmenes a sus respectivos servicios. No deben eliminarse ni reemplazarse sin realizar respaldos y revisar sus consecuencias.

### 10.3. Conexión privada con MySQL

El backend se comunica con MySQL mediante la red privada de Railway.

Las referencias internas utilizadas son:

```env
DB_HOST=${{MySQL.MYSQLHOST}}
DB_PORT=${{MySQL.MYSQLPORT}}
```

La base utilizada por la aplicación es `recoleccion_reciclables`, definida mediante `DB_NAME`.

No es necesario exponer públicamente el puerto de MySQL para que el backend pueda comunicarse con él.

### 10.4. Cuenta restringida de aplicación

En producción se utiliza la cuenta `reciclables_app`.

Sus privilegios se limitan a las operaciones requeridas por la aplicación:

| Tabla | Privilegios |
|---|---|
| `usuarios` | SELECT, INSERT |
| `categorias` | SELECT, INSERT, UPDATE |
| `solicitudes` | SELECT, INSERT, UPDATE |
| `historial` | SELECT, INSERT |
| `evidencias` | SELECT, INSERT |

La cuenta no requiere permisos para eliminar tablas o registros, modificar la estructura de la base de datos, administrar usuarios ni otorgar privilegios.

La configuración de privilegios debe realizarse mediante una cuenta administrativa autorizada.

## 11. Verificación de disponibilidad y conexión

El backend dispone de dos endpoints de comprobación:

| Endpoint | Función |
|---|---|
| `/api/health` | Verifica la disponibilidad del servidor HTTP. |
| `/api/health/db` | Verifica la conexión con MySQL. |

Un resultado exitoso en `/api/health` no garantiza que MySQL esté disponible.

Cuando MySQL deja de funcionar, las operaciones que dependen de la base de datos pueden responder con HTTP 503.

El backend permite recuperar conexiones cuando MySQL vuelve a estar disponible, en condiciones normales, sin requerir un reinicio manual.

Las operaciones de escritura fallidas no se reenvían automáticamente para evitar posibles duplicados.

## 12. Pruebas de persistencia y resultados

Durante las distintas etapas del desarrollo se realizaron verificaciones funcionales, de autorización, robustez, disponibilidad, seguridad e integración.

Se utilizaron Postman, PowerShell, el cliente de MySQL, el sistema de archivos, Flutter Web y los registros del backend y Railway.

### 12.1. Resultados generales

| Módulo o etapa | Resultado reportado |
|---|---:|
| Categorías | 15 comprobaciones |
| Evidencias fotográficas | 36 comprobaciones |
| Robustez y recuperación | 24/24 |
| Despliegue inicial | 8/8 |
| Seguridad y configuración final | 94 comprobaciones aprobadas |
| Integración en producción | 8/8 grupos |

Los resultados corresponden a distintas etapas del desarrollo y no representan una única suite automatizada. Algunas comprobaciones pueden repetirse entre etapas.

### 12.2. Robustez y recuperación de MySQL

Se reportaron 24 comprobaciones exitosas distribuidas en cuatro bloques:

| Bloque | Resultado |
|---|---:|
| Funcionamiento normal | 6/6 |
| Manejo de errores y permisos | 6/6 |
| Indisponibilidad de MySQL | 6/6 |
| Recuperación del servicio | 6/6 |

Entre los comportamientos verificados se encuentran:

- El backend permanece activo cuando MySQL deja de estar disponible.
- Las operaciones dependientes de MySQL responden con HTTP 503.
- El endpoint de salud general continúa disponible.
- Las conexiones pueden recuperarse cuando MySQL vuelve a funcionar.
- Las operaciones de escritura vuelven a estar disponibles.

### 12.3. Persistencia de datos y archivos en producción

En las verificaciones documentadas del Issue #94 se comprobó:

- La existencia de las cinco tablas principales en MySQL de producción.
- La persistencia de una solicitud registrada.
- La existencia del archivo físico de una evidencia en el volumen del backend.
- La relación entre la solicitud y su evidencia mediante consultas SQL.
- El acceso autorizado del propietario.
- El rechazo del acceso de otro usuario mediante HTTP 403.
- La conservación de la solicitud y la evidencia después de reiniciar el backend.

Estas pruebas permiten comprobar que los registros y archivos se conservan en sus respectivos medios de almacenamiento.

### 12.4. Pruebas integrales de producción

Se documentaron ocho grupos de pruebas sobre la API desplegada:

1. Inicio de sesión y generación de JWT.
2. Restricción de acceso a solicitudes ajenas.
3. Creación de categorías como operador.
4. Consulta de solicitudes canceladas.
5. Rechazo de finalización con cantidad igual a cero.
6. Finalización válida y registro en historial.
7. Carga de evidencias como operador.
8. Consulta de evidencias y descarga de archivos.

Los ocho grupos reportaron resultados aprobados.

## 13. Evidencias relacionadas

Las capturas de pantalla de las verificaciones de persistencia se encuentran en:

`docs/evidencias/persistencia-produccion/`

Entre ellas se incluyen:

| Archivo | Verificación |
|---|---|
| `VolumenBD.png` | Volumen persistente de MySQL. |
| `VolumenBack.png` | Volumen persistente del backend. |
| `ReinicioBack.png` | Conservación de datos después del reinicio. |
| `RegistroEvidencia.png` | Registro de una evidencia. |
| `DescargaEvidencia.png` | Consulta y descarga de una fotografía. |
| `AccesoDenegadoADatosDeOtraCuenta.png` | Restricción de acceso entre usuarios. |
| `VerificaciónMySQL.png` | Verificación de registros en MySQL. |
| `RelacionMySQL.png` | Comprobación de relaciones entre registros. |

También se encuentran evidencias de la inicialización de MySQL en:

`docs/evidencias/railway-mysql/`

## 14. Consideraciones y limitaciones

- La base de datos y el sistema de archivos son recursos independientes.
- La compensación ante errores de carga de evidencias no equivale a una transacción distribuida completamente atómica.
- Las fotografías se conservan en un volumen independiente de MySQL.
- La conservación de la información depende de mantener los volúmenes persistentes correctamente configurados.
- Las operaciones de escritura fallidas no se reenvían automáticamente.
- Los datos de `seed.sql` están destinados a desarrollo y pruebas, no a la inicialización indiscriminada de producción.
- Los resultados de las pruebas corresponden a diferentes etapas y pueden incluir comprobaciones repetidas.

## 15. Documentación relacionada

Para consultar información complementaria:

| Recurso | Ubicación |
|---|---|
| Documentación general del proyecto | `README.md` |
| Documentación técnica del backend | `backend/README.md` |
| Esquema de la base de datos | `database/schema.sql` |
| Datos iniciales | `database/seed.sql` |
| Contrato de la API | `docs/api-contract.md` |
| Diagrama entidad-relación | `docs/diagramas/ModeloEntidadRelacion.drawio.png` |
| Evidencias de persistencia | `docs/evidencias/persistencia-produccion/README.md` |
| Evidencias de MySQL en Railway | `docs/evidencias/railway-mysql/README.md` |


**Conclusión**

El sistema utiliza una base de datos relacional para administrar usuarios, categorías, solicitudes, evidencias e historial. La integridad se apoya en claves primarias, claves foráneas, restricciones de dominio y transacciones.

En producción, los registros de MySQL y los archivos fotográficos se conservan mediante volúmenes persistentes independientes. Las verificaciones documentadas comprobaron la relación entre ambos componentes, el control de acceso y la conservación de la información después del reinicio del backend.