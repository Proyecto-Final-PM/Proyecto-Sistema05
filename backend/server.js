require('dotenv').config({ path: require('path').join(__dirname, '.env') });

const app = require('./src/app');

const PORT = Number(process.env.PORT || 3000);
const HOST = '0.0.0.0';

app.listen(PORT, HOST, () => {
    console.log(`Servidor escuchando en ${HOST}:${PORT}`);
    console.log(`Acceso local: http://localhost:${PORT}`);
});