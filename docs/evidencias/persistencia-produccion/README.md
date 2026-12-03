# Persistencia de datos y evidencias en producción

**Issue:** #94  
**Rama:** `fix/persistencia-produccion`  
**Entorno:** Railway - Producción

## Objetivo

Verificar que los datos de las solicitudes y sus evidencias se conserven en producción, que los archivos se almacenen en un volumen persistente y que el acceso a las evidencias respete los permisos de los usuarios.

## Configuración de almacenamiento

- Base de datos: MySQL en Railway.
- Base de datos utilizada: `recoleccion_reciclables`.
- Volumen MySQL: `mysql-volume`.
- Punto de montaje MySQL: `/var/lib/mysql`.
- Volumen del backend: `proyecto-sistema05-volume`.
- Punto de montaje del backend: `/data`.
- Directorio de evidencias: `/data/uploads`.

## Verificaciones realizadas

### 1. Persistencia de MySQL

Se verificó mediante conexión directa a MySQL en producción que existen las cinco tablas:

- `usuarios`
- `categorias`
- `solicitudes`
- `evidencias`
- `historial`

### 2. Persistencia de solicitudes

Se consultó directamente la solicitud con ID 6.

- Usuario propietario: 7.
- Estado: `solicitada`.
- Descripción: prueba M2 de recolección de botellas de plástico.

### 3. Persistencia de evidencias

Se consultó directamente la evidencia con ID 2.

- Solicitud asociada: 6.
- Usuario propietario: 7.
- Archivo: `22e9336f-dd56-49dc-90b7-5cbafc782ab4.jpg`.

También se comprobó la existencia del archivo físico dentro del volumen persistente del backend.

### 4. Relación entre solicitud y evidencia

Se ejecutó una consulta JOIN entre las tablas `solicitudes` y `evidencias`.

El resultado confirmó que la evidencia 2 pertenece a la solicitud 6 y que ambas corresponden al usuario 7.

### 5. Acceso autorizado y no autorizado

- El propietario pudo consultar y descargar su evidencia.
- Otro usuario intentó acceder al archivo y recibió HTTP 403 (acceso prohibido).

### 6. Reinicio del backend

Se reinició el servicio del backend en Railway y se comprobó que volvió a iniciar correctamente.

Después del reinicio, la solicitud y la evidencia continuaron disponibles.

## Evidencias

`VolumenBD.png`:Volumen persistente de MySQL en Railway. 
`VolumenBack.png`:Volumen persistente del backend en Railway. 
`ReinicioBack.png`:Inicio del backend después del reinicio. 
`RegistroEvidencia.png`:Registro de evidencia mediante la API. 
`DescargaEvidencia.png`:Descarga correcta del archivo de evidencia. 
`AccesoDenegadoADatosDeOtraCuenta.png` | Denegación de acceso a otro usuario (HTTP 403). 
`VerificaciónMySQL.png`:Consulta directa de tablas, solicitud y evidencia. 
`RelacionMySQL.png`:Verificación de la relación entre solicitud y evidencia. 

## Resultado

Las verificaciones realizadas confirman la persistencia de los registros en MySQL, el almacenamiento de archivos en el volumen del backend, la relación correcta entre solicitudes y evidencias, el control de acceso y la conservación de los datos después del reinicio del backend.