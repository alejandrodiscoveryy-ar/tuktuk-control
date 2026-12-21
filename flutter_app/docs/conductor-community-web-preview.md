# Invitación al grupo oficial en TukTuk Conductor WebApp

- Inicio invita a un conductor nuevo tras confirmar el alta y solo durante las siguientes 72 horas. «Unirme al grupo» es la única acción. Abrir WhatsApp correctamente oculta el aviso antes del vencimiento. Si el enlace no abre, el aviso se mantiene. Nada de esto indica afiliación. No hay una fuente verificada del grupo para ocultarlo al detectar ingreso.
- Más → Comunidad conserva el enlace para quienes tienen un registro de conductor y no están suspendidos, incluso si el alta quedó incompleta, aunque hubieran terminado el registro antes de esta versión o descartado la bienvenida.
- La app comprueba que el propio perfil tenga un WhatsApp válido, sin mostrar el número. Si falta el número, la tarjeta Comunidad indica cómo completarlo y mantiene la invitación desactivada. Se pide usar esa cuenta; un administrador comprueba el número al aprobar en WhatsApp. No hay autoingreso ni autoaprobación.
- Solo WebApp. No altera Android, registro, foto, verificación, radar ni elegibilidad operativa.

La fecha límite se guarda por cuenta en el navegador usando la hora del servidor al confirmar el alta, con hora local solo si no está disponible. No se reinicia al recargar, modificar el perfil, ni registrar otra vez si el alta previa es detectable. El estado de descarte no se sincroniza entre navegadores.

## Configuración central

La WebApp espera que el proyecto devuelva texto o NULL en la RPC autenticada `get_my_tuktuk_conductor_group_invite_v1()`. El servidor debe comprobar con `auth.uid()` que exista un registro propio de conductor no suspendido y nunca devolver el enlace a usuarios anónimos u otras cuentas. Si no hay configuración, la consulta falla o devuelve un enlace no válido, Más → Comunidad mantiene la guía para conductores elegibles y no permite abrir el enlace. El enlace real no pertenece al código, metadata individual, configuración pública, caché persistente ni compilación.

La WebApp reutiliza el ciclo del alta y de carga del perfil, sin sondeos periódicos adicionales; conserva el enlace solo en memoria de la cuenta activa. El servidor configura un solo valor independientemente del número de conductores. La configuración real debe mantenerse fuera del repositorio.

## Validación WebApp

En un entorno aislado, usar una configuración con grupo de prueba y aprobación de nuevos miembros. Comprobar que el enlace aparece sin configurar metadata individual:

1. Entrar con Google y guardar un borrador incompleto. Inicio no debe mostrar invitación.
2. Terminar el alta de prueba y comprobar que Inicio habilita el botón si esa ficha tiene un WhatsApp válido.
3. Confirmar que Inicio muestra solo «Únete al grupo TukTuk Conductores» y el botón «Unirme al grupo», sin texto adicional ni URL visible. Más → Comunidad presenta el mismo título y botón.
4. Pulsar «Unirme al grupo» para abrir el enlace y comprobar que corresponde al grupo de prueba. Volver sin solicitar ingreso: la bienvenida ya no aparece, el enlace continúa en Más → Comunidad y no se registra afiliación. Simular un fallo al abrir WhatsApp: Inicio mantiene el aviso. Llegado el límite exacto de 72 horas, Inicio deja de mostrarla incluso si la pantalla seguía abierta; Más no cambia.
5. Repetir con un conductor activo registrado previamente: Más → Comunidad aparece sin forzar una bienvenida retroactiva.
6. Probar con un conductor activo o incompleto sin WhatsApp: ve Comunidad, pero no puede abrir el enlace hasta guardar su número.
7. Cambiar a una cuenta anónima o no elegible y comprobar que no aparece la invitación de la cuenta anterior. Confirmar que no hay cambio en Android.
