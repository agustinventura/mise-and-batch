# language: es
@hito-0.1 @CU-01
Característica: Selección y cambio rápido del perfil activo del hogar

  Escenario: 1.1 Selección inicial de perfil
    Dado un hogar con los perfiles fijos "Miembro A" y "Miembro B"
    Y el dispositivo aún no tiene un perfil seleccionado
    Cuando el usuario elige el perfil "Miembro A"
    Entonces el perfil activo del dispositivo es "Miembro A"
    Y al reabrir la aplicación el perfil activo sigue siendo "Miembro A"

  Escenario: 1.2 Cambio rápido de perfil
    Dado un hogar con los perfiles fijos "Miembro A" y "Miembro B"
    Y existe la receta compartida "Tortilla de patatas" en el catálogo
    Y el dispositivo está operando como "Miembro A"
    Cuando el usuario cambia el perfil activo a "Miembro B"
    Entonces el perfil activo del dispositivo es "Miembro B"
    Y el catálogo compartido conserva la receta "Tortilla de patatas"
