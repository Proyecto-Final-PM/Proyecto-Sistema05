const { rateLimit, ipKeyGenerator } = require('express-rate-limit');
const { isIP } = require('node:net');

function obtenerClaveIP(req) {
    const ipRailway = req.get('X-Real-IP');

    if (
        process.env.NODE_ENV === 'production' &&
        process.env.RATE_LIMIT_RAILWAY === 'true' &&
        ipRailway &&
        isIP(ipRailway)
    ) {
        return ipKeyGenerator(ipRailway);
    }

    return ipKeyGenerator(req.ip || req.socket.remoteAddress);
}

// Limitar intentos fallidos de inicio de sesión por IP.
const limitarLogin = rateLimit({
    keyGenerator: obtenerClaveIP,
    windowMs: 15 * 60 * 1000,
    limit: 10,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    skipSuccessfulRequests: true,

    message: {
        error: 'Demasiados intentos de inicio de sesión. Intenta nuevamente más tarde.'
    }
});

// Limitar registros de usuarios por IP.
const limitarRegistro = rateLimit({
    keyGenerator: obtenerClaveIP,
    windowMs: 60 * 60 * 1000,
    limit: 5,
    standardHeaders: 'draft-8',
    legacyHeaders: false,

    message: {
        error: 'Demasiadas solicitudes de registro. Intenta nuevamente más tarde.'
    }
});

// Limitar cargas de fotografías por usuario autenticado.
const limitarEvidencias = rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: 20,
    standardHeaders: 'draft-8',
    legacyHeaders: false,

    keyGenerator: (req) => {
        return `usuario:${req.usuario.id}`;
    },

    message: {
        error: 'Demasiadas solicitudes de carga de evidencias. Intenta nuevamente más tarde.'
    }
});

module.exports = {
    limitarLogin,
    limitarRegistro,
    limitarEvidencias
};
