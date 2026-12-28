# Recordatorio de perfil de conductor (Android y WebApp)

El aviso de Inicio está habilitado para el conductor de la cuenta autenticada
tanto en Android como en WebApp, sin metadatos, opt-in ni piloto individual.
Es una opción de presentación: no concede permisos, no suspende cuentas y no
altera el registro. No añade consultas; reutiliza la sesión y el perfil.

El aviso aparece cuando el perfil propio y no suspendido carece de un teléfono
válido o de una foto de conductor disponible registrada. El formato del teléfono
es el mismo que al guardar el perfil; no verifica que tenga WhatsApp. Una
referencia de foto cuenta solo si coincide con un recurso propio disponible de
tipo `driver_photo`. Un avatar de sesión de Google no sustituye esa foto; una
importación guardada como foto de conductor sí es un recurso válido. La existencia
del archivo no certifica que sea un retrato: la comprobación visual de la foto
para admisión en el grupo oficial es operativa, no reconocimiento facial.

## Validación de próxima versión

Usa un perfil de prueba incompleto sin atributo de piloto. En WebApp y Android,
comprueba los casos: falta teléfono, falta foto, faltan ambos y ambos completos.
La foto debe ser clara, individual y de rostro. La acción abre el registro
privado; tras guardar, el aviso solo cambia al confirmarse el servidor. Comprueba
también cierre de sesión, cambio de cuenta, perfil suspendido y error al guardar.
No borres ni reemplaces fotos de perfiles reales para probar. No hace falta
activar el antiguo atributo de piloto; ya no se consulta.
