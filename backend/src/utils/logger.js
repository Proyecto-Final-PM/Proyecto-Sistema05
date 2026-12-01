// Registrar errores sin exponer información sensible.
function registrarError(contexto) {
    const fecha = new Date().toISOString();

    console.error(`[${fecha}] [ERROR] ${contexto}`);
}

// Registrar advertencias sin exponer información sensible.
function registrarAdvertencia(contexto) {
    const fecha = new Date().toISOString();

    console.warn(`[${fecha}] [WARN] ${contexto}`);
}

module.exports = {
    registrarError,
    registrarAdvertencia
};