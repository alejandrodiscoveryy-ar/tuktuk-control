# Invitación al grupo oficial en TukTuk Conductor WebApp

- El aviso en Inicio se muestra tras una finalización del alta aprobada por el servidor. «Ahora no» o abrir el enlace retira el aviso en esa cuenta y navegador, sin alterar el alta ni registrar afiliación.
- Más → Comunidad conserva el enlace para todos los conductores activos, aunque hubieran terminado el registro antes de esta versión o descartado la bienvenida.
- La app solo muestra los cuatro últimos dígitos del WhatsApp del propio perfil. Si falta el número, la tarjeta Comunidad indica cómo completarlo y mantiene la invitación desactivada. Se pide usar esa cuenta; un administrador comprueba el número al aprobar en WhatsApp. No hay autoingreso ni autoaprobación.
- Solo WebApp. No altera Android, registro, foto, verificación, radar ni elegibilidad operativa.

## Configuración central

La WebApp espera que el proyecto devuelva texto o NULL en la RPC autenticada `get_my_tuktuk_conductor_group_invite_v1()`. El servidor debe comprobar con `auth.uid()` que sea el propio conductor activo y nunca devolver el enlace a usuarios anónimos u otras cuentas. Si no hay configuración, la consulta falla o devuelve un enlace no válido, no se muestra la invitación. El enlace real no pertenece al código, metadata individual, configuración pública, caché persistente ni compilación.

La WebApp reutiliza el ciclo del alta y de carga del perfil, sin sondeos periódicos adicionales; conserva el enlace solo en memoria de la cuenta activa. El servidor configura un solo valor independientemente del número de conductores. La configuración real debe mantenerse fuera del repositorio.

## Validación WebApp

En un entorno aislado, usar una configuración con grupo de prueba y aprobación de nuevos miembros. Comprobar que el enlace aparece sin configurar metadata individual:

1. Entrar con Google y guardar un borrador incompleto. Inicio no debe mostrar invitación.
2. Terminar el alta de prueba y comprobar que Inicio muestra la terminación del WhatsApp de esa ficha.
3. Pulsar «Ahora no» y recargar. El aviso ya no aparece para esa cuenta, pero el enlace sigue en Más → Comunidad.
4. Abrir el enlace y comprobar que corresponde al grupo de prueba. Volver sin solicitar ingreso: la app no debe registrar una afiliación.
5. Repetir con un conductor activo registrado previamente: Más → Comunidad aparece sin forzar una bienvenida retroactiva.
6. Probar con un conductor activo sin WhatsApp: ve Comunidad, pero no puede abrir el enlace hasta guardar su número.
7. Cambiar a una cuenta anónima o no elegible y comprobar que el enlace y la terminación anterior no aparecen. Confirmar que no hay cambio en Android.
