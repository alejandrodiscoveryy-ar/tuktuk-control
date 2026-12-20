# Piloto privado del recordatorio de perfil

El aviso de Inicio está apagado por defecto. Solo se muestra si la sesión
actual corresponde al perfil cargado y su `app_metadata` contiene
`tuktuk_driver_photo_reminder_pilot: true` como booleano. Es una opción de
presentación, no concede permisos ni altera el proceso de registro. No añade
consultas: reutiliza los datos de la sesión y el perfil.

La publicación del código no activa el piloto. Si se decide validarlo en la
WebApp con una cuenta real, un operador autorizado debe verificar primero la
cuenta exacta y activar únicamente ese atributo en sus metadatos gestionados
por Auth, preservando los demás. No guardar identificadores de cuentas en
GitHub. La sesión debe renovarse (o volverse a iniciar) para recibir el cambio.
Mantener el flujo normal de Google y no compartir credenciales.

Entra en Inicio con la cuenta autorizada. El aviso solo debe salir si tiene
perfil de conductor y le falta una foto registrada o un teléfono válido en el
campo «WhatsApp / teléfono». El aviso pide únicamente lo que falta. El formato
válido es el mismo que se comprueba al guardar el perfil, no una verificación
de que el número tiene WhatsApp. En otra cuenta y tras cerrar sesión no debe
aparecer. La acción abre el flujo privado de la cuenta. Comprueba que al
guardar solo quede el aviso del dato que falte o se oculte si ya están ambos.
Para provocar un caso incompleto usa un perfil de prueba, no borres ni
reemplaces el teléfono o la foto real.
Después del piloto, retirar solo el atributo y renovar la sesión de prueba.

## Disponibilidad en la WebApp de Conductor

En la WebApp el aviso se evalúa para el conductor de la sesión sin un opt-in
individual. La cuenta debe coincidir con el perfil cargado. Una referencia
de foto cuenta solo si coincide con una foto de conductor disponible en los
recursos propios devueltos por el mismo perfil. Un avatar de sesión de Google
no sustituye esa foto; una importación guardada como foto de conductor sí es
un recurso válido. El código nativo mantiene la condición anterior del piloto.
