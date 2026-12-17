class_name Layers
## Capas de física del proyecto como máscaras de bits, para no repetir números sueltos en el
## código. Son las mismas de Project Settings > Layer Names > 3D Physics: si se agrega una
## capa allá, se agrega acá.

const PLAYER := 1 << 0        ## capa 1: el cuerpo de los jugadores
const DRONE := 1 << 1         ## capa 2: los drones
const GRINDABLE := 1 << 2     ## capa 3: rieles y bordes para grindar
const VERT := 1 << 3          ## capa 4: transiciones (half-pipe), se patinan desde el piso
const WALLRIDE := 1 << 4      ## capa 5: muros para wallride
const INTERACTABLE := 1 << 5  ## capa 6: áreas que se usan con `interact` (ver Interactable)
const GROUND := 1 << 6        ## capa 7: áreas de agua, pasto o escombros (ver Ground)
const TERRAIN := 1 << 7       ## capa 8: el mundo sólido
const ENEMY := 1 << 8        ## capa 9: drones y cámaras enemigos (los chocan el dron y las piedras)
