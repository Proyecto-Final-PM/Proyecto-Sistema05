# Evidencias - Despliegue de MySQL en Railway

**Issue relacionado:** #92  
**Rama:** `feature/despliegue-mysql`  
**Proyecto:** Sistema de Recolección de Reciclables

## 1. Descripción

Se realizó el despliegue del servicio MySQL en Railway, dentro del entorno `production`, para disponer de una base de datos remota del sistema.

La base de datos `recoleccion_reciclables` fue inicializada utilizando los archivos `schema.sql` y `seed.sql` del proyecto.

## 2. Evidencias del despliegue

`MySQLOnline.png`: Servicio MySQL desplegado y en estado Online en Railway. 
`Usuarios.png`: Consulta de los registros iniciales de la tabla usuarios. 
`Categorias.png`: Consulta de los registros iniciales de la tabla categorias. 
`Solicitudes.png`: Consulta de los registros iniciales de la tabla solicitudes. 
`Evidencias.png`: Consulta de la tabla evidencias. 
`Historial.png`: Consulta de la tabla historial. 

## 3. Estructura de la base de datos

Se verificó la creación de las cinco tablas:

- `usuarios`
- `categorias`
- `solicitudes`
- `evidencias`
- `historial`

## 4. Datos iniciales

La importación de `seed.sql` permitió verificar:

- 2 usuarios de prueba.
- 4 categorías de reciclables.
- 4 solicitudes de ejemplo.

Las tablas `evidencias` e `historial` se encuentran creadas correctamente. Es normal que no tengan registros iniciales, ya que el archivo de semillas no inserta datos en ellas.

## 5. Restricciones e integridad

Se verificaron las siguientes restricciones:

- Claves primarias de las cinco tablas.
- Claves foráneas para las relaciones entre tablas.
- Restricciones UNIQUE para el correo de usuarios y el nombre de las categorías.
- Validaciones CHECK para latitud, longitud, cantidad recolectada y solicitudes finalizadas.

También se comprobó la conexión privada mediante un túnel de Railway durante las pruebas.

## 6. Resultado

El despliegue e inicialización de MySQL se completaron correctamente.

El servicio permanece disponible en Railway y las cinco tablas, junto con los datos iniciales, fueron verificadas desde la interfaz Database → Data.
