
const pool = require('../config/db');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('node:crypto');

const COSTO_BCRYPT = 10;
const ROLES_VALIDOS = ['usuario', 'operador'];

// Hash auxiliar para realizar una comparación incluso
// cuando el correo proporcionado no existe.
const HASH_AUXILIAR = bcrypt.hashSync(
    crypto.randomBytes(32).toString('hex'),
    COSTO_BCRYPT
);

// Buscar un usuario por correo.
async function buscarPorCorreo(correo) {
    const [filas] = await pool.execute(
        `SELECT id, nombre, correo, password_hash, rol
         FROM usuarios
         WHERE correo = ?
         LIMIT 1`,
        [correo]
    );

    return filas[0] || null;
}

// Buscar un usuario por ID sin devolver su contraseña.
async function buscarPorId(id) {
    const [filas] = await pool.execute(
        `SELECT id, nombre, correo, rol
         FROM usuarios
         WHERE id = ?
         LIMIT 1`,
        [id]
    );

    return filas[0] || null;
}

// Registrar un nuevo usuario.
async function registrarUsuario(nombre, correo, password) {
    const passwordHash = await bcrypt.hash(
        password,
        COSTO_BCRYPT
    );

    const [resultado] = await pool.execute(
        `INSERT INTO usuarios
         (nombre, correo, password_hash, rol)
         VALUES (?, ?, ?, 'usuario')`,
        [nombre, correo, passwordHash]
    );

    return await buscarPorId(resultado.insertId);
}

// Validar las credenciales del usuario.
async function validarCredenciales(correo, password) {
    const usuario = await buscarPorCorreo(correo);

    // Realizar siempre una comparación bcrypt,
    // incluso cuando el usuario no existe.
    const hash = usuario
        ? usuario.password_hash
        : HASH_AUXILIAR;

    const passwordValido = await bcrypt.compare(
        password,
        hash
    );

    // Rechazar credenciales incorrectas o roles inválidos.
    if (
        !usuario ||
        !passwordValido ||
        !ROLES_VALIDOS.includes(usuario.rol)
    ) {
        return null;
    }

    // Devolver únicamente los datos públicos.
    return {
        id: usuario.id,
        nombre: usuario.nombre,
        correo: usuario.correo,
        rol: usuario.rol
    };
}

// Generar un token JWT.
function generarToken(usuario) {
    const secreto = process.env.JWT_SECRET;

    if (!secreto || !secreto.trim()) {
        throw new Error('Configuración JWT no disponible');
    }

    // Verificar los datos antes de generar el token.
    if (
        !usuario ||
        !Number.isSafeInteger(usuario.id) ||
        usuario.id <= 0 ||
        !ROLES_VALIDOS.includes(usuario.rol)
    ) {
        throw new Error('Datos de autenticación inválidos');
    }

    return jwt.sign(
        {
            id: usuario.id,
            rol: usuario.rol
        },
        secreto,
        {
            algorithm: 'HS256',
            expiresIn: process.env.JWT_EXPIRES_IN || '1h'
        }
    );
}

module.exports = {
    buscarPorCorreo,
    buscarPorId,
    registrarUsuario,
    validarCredenciales,
    generarToken
};
