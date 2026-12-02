const jwt = require('jsonwebtoken');
const db = require('../config/db');
const { registrarError } = require('../utils/logger');

const ROLES_VALIDOS = ['usuario', 'operador'];
const MENSAJE_401 = 'Token ausente, inválido o vencido';

async function verificarToken(req, res, next) {
    const secreto = process.env.JWT_SECRET;

    // Verificar que exista el secreto de autenticación.
    if (!secreto) {
        registrarError('[Auth] Configuración JWT no disponible.');

        return res.status(500).json({
            error: 'Error interno del servidor'
        });
    }

    // Validar el encabezado de autorización.
    const encabezado = req.headers.authorization;

    if (typeof encabezado !== 'string') {
        return res.status(401).json({
            error: MENSAJE_401
        });
    }

    // Comprobar el formato Bearer y la estructura del JWT.
    const coincidencia = encabezado.match(
        /^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/i
    );

    if (!coincidencia) {
        return res.status(401).json({
            error: MENSAJE_401
        });
    }

    const token = coincidencia[1];

    let payload;

    // Verificar la firma y vigencia del token.
    try {
        payload = jwt.verify(token, secreto, {
            algorithms: ['HS256']
        });
    } catch (error) {
        return res.status(401).json({
            error: MENSAJE_401
        });
    }

    // Validar el contenido del token.
    if (
        !payload ||
        typeof payload !== 'object' ||
        !Number.isSafeInteger(payload.id) ||
        payload.id <= 0 ||
        !ROLES_VALIDOS.includes(payload.rol) ||
        !Number.isSafeInteger(payload.exp) ||
        payload.exp <= Math.floor(Date.now() / 1000)
    ) {
        return res.status(401).json({
            error: MENSAJE_401
        });
    }

    // Comprobar que el usuario y su rol sigan vigentes.
    try {
        const [usuarios] = await db.execute(
            'SELECT id, rol FROM usuarios WHERE id = ? LIMIT 1',
            [payload.id]
        );

        const usuario = usuarios[0];

        if (
            !usuario ||
            !ROLES_VALIDOS.includes(usuario.rol) ||
            usuario.rol !== payload.rol
        ) {
            return res.status(401).json({
                error: MENSAJE_401
            });
        }

        // Utilizar los datos actuales de la base de datos.
        req.usuario = {
            id: usuario.id,
            rol: usuario.rol
        };
    } catch (error) {
        // Delegar los errores de MySQL al middleware central.
        return next(error);
    }

    return next();
}

module.exports = { verificarToken };
