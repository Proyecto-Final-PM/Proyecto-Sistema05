
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const db = require('./config/db');
const pruebaRoutes = require('./routes/prueba.routes');
const authRoutes = require('./routes/auth.routes');
const solicitudesRoutes = require('./routes/solicitudes.routes');
const { rutaNoEncontrada, manejarErrores } = require('./middlewares/errorHandler');
const categoriasRoutes = require('./routes/categorias.routes');
const evidenciasRoutes = require('./routes/evidencias.routes');
const { registrarError } = require('./utils/logger');

const app = express();

const esProduccion = process.env.NODE_ENV === 'production';

// Evitar revelar que el servidor utiliza Express.
app.disable('x-powered-by');

// Encabezados HTTP de seguridad.
app.use(helmet({
    crossOriginResourcePolicy: {
        policy: 'cross-origin'
    },
    strictTransportSecurity: esProduccion
        ? {
            maxAge: 31536000,
            includeSubDomains: true
        }
        : false
}));

// Orígenes autorizados mediante variables de entorno.
const origenesPermitidos = (process.env.CORS_ORIGIN || '')
    .split(',')
    .map(origen => origen.trim())
    .filter(Boolean);

const opcionesCors = {
    origin: (origin, callback) => {
        // Permitir clientes sin encabezado Origin,
        // como Postman y aplicaciones móviles nativas.
        if (!origin) {
            return callback(null, true);
        }

        // Verificar si el origen está autorizado.
        if (origenesPermitidos.includes(origin)) {
            return callback(null, true);
        }

        // No proporcionar permisos CORS al origen.
        return callback(null, false);
    },

    // Métodos utilizados por la API.
    methods: [
        'GET',
        'HEAD',
        'POST',
        'PUT',
        'PATCH',
        'OPTIONS'
    ],

    // Encabezados necesarios para JSON y autenticación JWT.
    allowedHeaders: [
        'Content-Type',
        'Authorization'
    ],

    // La autenticación utiliza Bearer Token, no cookies.
    credentials: false,

    optionsSuccessStatus: 204
};

app.use(cors(opcionesCors));

// Limitar el tamaño de los cuerpos JSON.
// Las fotografías tienen su propio límite mediante Multer.
app.use(express.json({
    limit: '100kb'
}));

app.use('/api/categorias', categoriasRoutes);
app.use('/api', evidenciasRoutes);

// Estado general de la API.
app.get('/api/health', (req, res) => {
    res.json({
        status: 'ok',
        message: 'API de Recolección de Reciclables funcionando'
    });
});

// Estado de la conexión con MySQL.
app.get('/api/health/db', async (req, res) => {
    try {
        await db.query('SELECT 1');

        res.status(200).json({
            status: 'ok',
            message: 'Conexión con la base de datos establecida correctamente'
        });
    } catch (error) {
        // Evitar la exposición de información interna.
        registrarError('[MySQL] No fue posible verificar la conexión.');

        res.status(503).json({
            status: 'error',
            message: 'No fue posible conectar con la base de datos'
        });
    }
});

// Habilitar rutas de prueba únicamente en entornos autorizados.
if (['development', 'test'].includes(process.env.NODE_ENV)) {
    app.use('/api/prueba', pruebaRoutes);
}

// Rutas de autenticación y solicitudes.
app.use('/api/auth', authRoutes);
app.use('/api/solicitudes', solicitudesRoutes);

// Manejo de errores.
app.use(rutaNoEncontrada);
app.use(manejarErrores);

module.exports = app;
