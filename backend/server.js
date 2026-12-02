
const path = require('path');

require('dotenv').config({
    path: path.join(__dirname, '.env'),
    quiet: true
});

// Validar el entorno de ejecución.
const NODE_ENV = process.env.NODE_ENV || 'development';
const entornosPermitidos = ['development', 'test', 'production'];

if (!entornosPermitidos.includes(NODE_ENV)) {
    console.error('Error: NODE_ENV no es válido.');
    process.exit(1);
}

process.env.NODE_ENV = NODE_ENV;

// Validar configuración obligatoria en producción.
if (NODE_ENV === 'production') {
    const variablesObligatorias = [
        'JWT_SECRET',
        'JWT_EXPIRES_IN',
        'DB_HOST',
        'DB_PORT',
        'DB_USER',
        'DB_PASSWORD',
        'DB_NAME',
        'CORS_ORIGIN',
        'UPLOADS_DIR'
    ];

    const variablesFaltantes = variablesObligatorias.filter(
        (variable) => !process.env[variable]?.trim()
    );

    if (variablesFaltantes.length > 0) {
        console.error(
            'Error: faltan variables de producción:',
            variablesFaltantes.join(', ')
        );

        process.exit(1);
    }

    // Verificar la longitud mínima del secreto JWT.
    if (process.env.JWT_SECRET.length < 64) {
        console.error(
            'Error: JWT_SECRET no cumple la longitud mínima de seguridad.'
        );

        process.exit(1);
    }

    // Impedir el uso de la cuenta administrativa de MySQL.
    if (process.env.DB_USER.trim().toLowerCase() === 'root') {
        console.error(
            'Error: no se permite utilizar root en producción.'
        );

        process.exit(1);
    }

    // Validar el puerto de MySQL.
    const dbPort = Number(process.env.DB_PORT);

    if (!Number.isInteger(dbPort) || dbPort < 1 || dbPort > 65535) {
        console.error('Error: DB_PORT no es válido.');
        process.exit(1);
    }

    // Verificar que el almacenamiento utilice una ruta absoluta.
    if (!path.isAbsolute(process.env.UPLOADS_DIR)) {
        console.error(
            'Error: UPLOADS_DIR debe ser una ruta absoluta en producción.'
        );

        process.exit(1);
    }
}

// Configuración del servidor.
const PORT = Number(process.env.PORT ?? 3000);
const HOST = '0.0.0.0';

if (!Number.isInteger(PORT) || PORT < 1 || PORT > 65535) {
    console.error('Error: PORT no es válido.');
    process.exit(1);
}

// Cargar la aplicación después de validar la configuración.
const app = require('./src/app');

app.listen(PORT, HOST, () => {
    console.log(`Servidor escuchando en ${HOST}:${PORT}`);
    console.log(`Entorno de ejecución: ${NODE_ENV}`);

    if (NODE_ENV !== 'production') {
        console.log(`API local: http://localhost:${PORT}/api`);
    }
});
