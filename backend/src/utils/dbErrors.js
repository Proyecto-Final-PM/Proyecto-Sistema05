// Errores relacionados con la disponibilidad de MySQL.
const CODIGOS_CONEXION = new Set([
    'ECONNREFUSED',
    'ECONNRESET',
    'ETIMEDOUT',
    'EHOSTUNREACH',
    'ENETUNREACH',
    'EPIPE',
    'ENOTFOUND',
    'EAI_AGAIN',
    'PROTOCOL_CONNECTION_LOST',
    'PROTOCOL_SEQUENCE_TIMEOUT',
    'PROTOCOL_ENQUEUE_AFTER_FATAL_ERROR',
    'ER_CON_COUNT_ERROR',
    'ER_SERVER_SHUTDOWN',
    'ER_TOO_MANY_USER_CONNECTIONS'
]);

// Identificar errores de conexión o saturación del pool.
function esErrorConexionDB(error) {
    if (!error) {
        return false;
    }

    if (CODIGOS_CONEXION.has(error.code)) {
        return true;
    }

    // MySQL2 puede generar errores del pool sin código.
    if (
        error.message === 'Queue limit reached.' ||
        error.message === 'No connections available.'
    ) {
        return true;
    }

    // Revisar errores agrupados de conexión.
    if (Array.isArray(error.errors)) {
        return error.errors.some(esErrorConexionDB);
    }

    return false;
}

module.exports = {
    esErrorConexionDB
};