const mysql = require('mysql2/promise');

// Obtener parámetros numéricos válidos desde las variables de entorno.
function obtenerEntero(nombre, valorPredeterminado, minimo, maximo) {
    const valor = Number(process.env[nombre]);

    if (
        !Number.isInteger(valor) ||
        valor < minimo ||
        valor > maximo
    ) {
        return valorPredeterminado;
    }

    return valor;
}

// Configuración de los límites del pool.
const connectionLimit = obtenerEntero(
    'DB_CONNECTION_LIMIT', 10, 1, 100
);

const queueLimit = obtenerEntero(
    'DB_QUEUE_LIMIT', 50, 1, 1000
);

const connectTimeout = obtenerEntero(
    'DB_CONNECT_TIMEOUT', 5000, 1000, 60000
);

const maxIdle = Math.min(
    obtenerEntero('DB_MAX_IDLE', 5, 0, 100),
    connectionLimit
);

const idleTimeout = obtenerEntero(
    'DB_IDLE_TIMEOUT', 60000, 1000, 600000
);

// Pool de conexiones reutilizables con MySQL.
const pool = mysql.createPool({
    host: process.env.DB_HOST || '127.0.0.1',
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'recoleccion_reciclables',

    waitForConnections: true,
    connectionLimit,
    queueLimit,
    connectTimeout,
    maxIdle,
    idleTimeout,

    enableKeepAlive: true,
    keepAliveInitialDelay: 0
});

module.exports = pool;