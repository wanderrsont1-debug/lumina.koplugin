-- lumina/data/icon_words.lua — Lumina
-- The words that find an icon in the search of the icon picker (ui/icon_picker.lua). The names of the files are in
-- English: here is what each picture is in Portuguese and in Spanish. The words of the genres (data/genre_icons.lua) and the
-- names of the subjects (data/icon_themes.lua) find them too.
--
--   IconWords.find(query)    the names of the plugin's icons for what was typed, the best ones first. Accents and capitals
--                            do not matter; each word typed has to be the start of a word of the icon
--   IconWords.of(name)       the words of an icon, or nil (for the tests)
--
-- A line for each icon, with no accents: first the picture, then what it is used for: the ones where the word
-- comes earlier are shown earlier.

local Alphabet   = require("lumina.data.alphabet")
local GenreIcons = require("lumina.data.genre_icons")
local IconThemes = require("lumina.data.icon_themes")

local IconWords = {}

local WORDS = [[
    book                    livro libro
    book-open               livro aberto libro abierto ler lendo leer leyendo leitura lectura
    book-open-text          livro aberto texto libro abierto ler leer leitura lectura
    book-text               livro texto libro
    book-marked             livro marcado marcador libro colecao coleccion
    book-open-check         livro lido terminado libro leido
    book-check              livro lido pronto terminado libro leido listo
    book-dashed             livro tracejado rascunho libro borrador
    book-x                  livro remover abandonado libro quitar
    book-lock               livro trancado fechado proibido libro bloqueado prohibido
    book-heart              livro coracao favorito amor libro corazon
    book-user               livro pessoa autor libro persona
    book-image              livro imagem ilustrado libro imagen foto
    book-type               livro letra fonte libro tipografia
    book-a                  livro letra dicionario libro diccionario alfabeto
    book-headphones         livro audio fone audiolivro libro auriculares ouvir oir
    book-copy               livros copia volumes libros copiar
    book-plus               livro adicionar mais novo libro agregar anadir mas nuevo
    book-search             livro buscar procurar lupa libro
    my-books                meus livros biblioteca estante mis libros
    my-books-filled         meus livros biblioteca estante cheio mis libros lleno
    library-big             biblioteca estante livros libros
    square-library          biblioteca estante livros libros quadrado cuadrado
    bookmark                marcador favorito salvar marcapaginas guardar
    bookmark-plus           marcador adicionar mais marcapaginas agregar anadir mas
    bookmark-check          marcador pronto salvo marcapaginas listo guardado
    highlight               destaque marca texto grifo grifar sublinhar resaltar resaltado marcador
    pencil                  lapis escrever editar lapiz escribir
    pen-line                caneta escrever pluma boligrafo escribir firmar
    square-pen              editar escrever caneta escribir boligrafo nota
    notebook                caderno cuaderno libreta
    notebook-pen            caderno caneta diario cuaderno escribir anotar
    notebook-text           caderno texto notas cuaderno
    notepad-text            bloco notas anotacao anotacoes bloc anotacion
    sticky-note             nota adesiva post lembrete recado recordatorio papel
    message-square-text     mensagem comentario conversa balao mensaje charla
    quote                   citacao aspas frase cita comillas
    text-quote              citacao texto aspas cita comillas
    newspaper               jornal noticia noticias periodico diario revista
    scroll-text             pergaminho rolo papiro texto pergamino rollo
    file-text               arquivo documento texto archivo folha hoja

    wand-sparkles           varinha magica magia varita fantasia
    sword                   espada arma cavaleiro caballero
    swords                  espadas batalha duelo batalla guerra
    castle                  castelo fortaleza castillo medieval
    axe                     machado hacha
    bow-arrow               arco flecha arqueiro arquero
    flame-kindling          fogueira fogo acampamento hoguera fogata fuego
    amphora                 anfora vaso jarro grecia mitologia
    pyramid                 piramide egito egipto
    crown                   coroa rei rainha corona rey reina
    rocket                  foguete espaco nave cohete espacio
    orbit                   orbita planeta sistema solar espaco espacio
    bot                     robo robot
    cpu                     processador chip procesador
    cog                     engrenagem engranaje roda rueda ajuste
    radiation               radiacao nuclear radiactivo
    biohazard               risco biologico perigo virus riesgo peligro
    infinity                infinito
    ghost                   fantasma terror assombracao
    skull                   caveira cranio calavera craneo morte muerte
    bone                    osso hueso
    moon-star               lua estrela noite luna estrella noche
    venetian-mask           mascara carnaval veneza venecia
    hat-glasses             detetive espiao chapeu oculos detective espia sombrero gafas
    siren                   sirene policia sirena emergencia
    fingerprint             digital impressao dedo huella
    search-alert            busca investigacao lupa alerta busqueda investigacion
    bomb                    bomba explosao explosion
    shield                  escudo protecao proteccion defesa defensa
    heart-handshake         coracao maos amizade corazon manos amistad
    message-circle-heart    mensagem coracao amor mensaje corazon
    heart-crack             coracao partido roto corazon tristeza
    rose                    rosa flor
    rainbow                 arco iris arcoiris
    origami                 origami dobradura papel passaro pajaro
    chess-knight            cavalo xadrez caballo ajedrez
    anchor                  ancora ancla mar navio barco
    laugh                   risada riso rir risa reir rosto cara
    drama                   mascaras teatro drama comedia
    theater                 teatro palco cortina escenario telon
    clapperboard            claquete cinema claqueta cine
    film                    filme rolo pelicula cine cinema
    music                   musica nota
    guitar                  violao guitarra
    disc-3                  disco vinil vinilo
    mic-vocal               microfone cantar canto microfono
    podcast                 podcast antena transmissao transmision
    feather                 pena pluma escritor poesia
    baby                    bebe nene
    backpack                mochila escola escuela viagem viaje
    toy-brick               brinquedo bloco lego juguete ladrillo
    landmark                monumento museu museo banco templo historia
    scroll                  pergaminho papiro rolo pergamino historia
    columns-4               colunas columnas grecia roma
    omega                   omega grego griego letra
    user-round-pen          pessoa caneta autor biografia persona escritor
    users-round             pessoas grupo personas gente
    vote                    voto urna eleicao eleccion votar
    gavel                   martelo juiz lei justica martillo juez ley justicia
    scale                   balanca justica balanza justicia equilibrio
    megaphone               megafone altavoz alto falante anuncio
    speech                  fala discurso falar hablar habla
    church                  igreja iglesia capela capilla
    cross                   cruz cristo religiao religion
    mosque                  mesquita mezquita
    hands-folded            maos oracao rezar manos oracion orar gratidao
    sprout                  broto planta crescer brote crecer muda
    brain                   cerebro mente
    lightbulb               lampada ideia luz bombilla idea foco
    house-heart             casa coracao familia lar corazon hogar
    venus                   venus feminino mulher femenino mujer
    mars                    marte masculino homem hombre
    accessibility           acessibilidade accesibilidad cadeirante pessoa
    piggy-bank              cofrinho porquinho poupanca alcancia hucha ahorro cerdito
    coins                   moedas dinheiro monedas dinero
    hand-coins              mao moedas doacao mano monedas donacion
    handshake               aperto maos acordo apreton manos acuerdo
    briefcase-business      maleta pasta negocios trabalho maletin trabajo
    atom                    atomo fisica
    dna                     dna adn genetica
    test-tube               tubo ensaio ensayo laboratorio quimica
    flask-conical           frasco quimica laboratorio matraz ciencia
    microscope              microscopio
    telescope               telescopio luneta
    pi                      pi matematica
    sigma                   sigma soma suma matematica
    code                    codigo programacao programacion
    brain-circuit           cerebro circuito inteligencia artificial
    database                banco dados base datos
    stethoscope             estetoscopio medico doutor doctor
    heart-pulse             coracao batimento pulso corazon latido saude salud
    syringe                 seringa vacina jeringa vacuna injecao inyeccion
    pill                    pilula remedio comprimido pastilla medicamento capsula
    dumbbell                haltere peso academia pesa gimnasio treino
    biceps-flexed           biceps musculo forca braco fuerza brazo
    volleyball              volei bola voleibol pelota balon
    chef-hat                chapeu cozinheiro cozinha gorro cocinero cocina
    cooking-pot             panela cozinha comida olla cocina
    wine                    vinho taca vino copa
    palette                 paleta tinta cores pintura arte colores
    camera                  camera foto fotografia camara
    building-2              predio edificio cidade ciudad arquitetura arquitectura
    drafting-compass        compasso desenho compas dibujo
    pencil-ruler            lapis regua lapiz regla desenho dibujo
    hammer                  martelo ferramenta martillo herramienta
    spool                   carretel linha costura carrete hilo
    shirt                   camisa camiseta roupa ropa moda
    paw-print               pata animal pegada huella bicho
    shovel                  pa jardim jardin cavar
    tractor                 trator fazenda granja campo
    recycle                 reciclar reciclagem reciclaje ecologia
    fishing-rod             vara pesca pescar cana
    car                     carro auto coche automovel

    home                    casa inicio hogar
    home-filled             casa inicio hogar cheio lleno
    like                    coracao curtir favorito gostar corazon gusta
    like-filled             coracao curtir favorito cheio corazon lleno
    img-folder-fav          pasta favorita estrela carpeta favoritos
    img-folder-fav-filled   pasta favorita estrela cheia carpeta favoritos
    user                    usuario pessoa perfil persona
    users                   usuarios pessoas grupo personas gente
    tag                     etiqueta genero preco precio
    tags                    etiquetas generos
    folder                  pasta carpeta
    folders                 pastas carpetas
    folder-open             pasta aberta carpeta abierta
    folder-heart            pasta coracao favorita carpeta corazon
    folder-plus             pasta nova adicionar carpeta nueva anadir
    folder-search           pasta buscar procurar carpeta
    archive                 arquivo caixa archivo caja guardar
    archive-restore         arquivo restaurar archivo caja recuperar
    inbox                   entrada caixa bandeja recebidos
    package                 pacote caixa paquete caja
    layers                  camadas pilha capas
    gallery-horizontal-end  galeria fila horizontal carrossel
    gallery-vertical-end    galeria pilha vertical
    shelving-unit           estante prateleira estanteria movel
    store                   loja tienda livraria libreria mercado
    warehouse               deposito galpao armazem almacen
    grid                    grade cuadricula rejilla capas
    grid-3x3                grade cuadricula rejilla capas
    list                    lista
    layout-list             lista itens elementos
    layout-dashboard        painel panel blocos
    timeline                linha do tempo linea de tiempo datas fechas meses historico
    list-checks             lista tarefas tareas verificar
    list-ordered            lista numerada fila ordem orden numeros
    list-filter             filtro filtrar lista
    funnel                  funil filtro embudo filtrar
    adjust                  ajustar ajuste controles
    arrow-down-a-z          ordem alfabetica ordenar orden letras
    arrow-down-wide-narrow  ordenar decrescente descendente orden maior mayor
    arrow-up-wide-narrow    ordenar crescente ascendente orden menor
    search                  buscar busca procurar pesquisar pesquisa lupa busqueda
    history                 historico historial relogio recentes recientes
    dices                   dados sorte sortear jogo suerte azar aleatorio
    shuffle                 embaralhar aleatorio sortear mezclar

    stats                   estatisticas grafico barras estadisticas
    chart-line              grafico linha linea
    chart-area              grafico area
    chart-pie               grafico pizza circular
    trending-up             subindo tendencia crescer subir crecer alta
    target                  alvo meta mira objetivo blanco diana
    goal                    meta objetivo chegada bandeira bandera
    flag                    bandeira bandera
    flame                   chama fogo sequencia llama fuego racha
    award                   premio medalha medalla
    trophy                  trofeu taca trofeo copa premio
    medal                   medalha medalla premio
    graduation-cap          formatura capelo escola universidade graduacion escuela universidad educacao educacion
    clock                   relogio hora tempo reloj tiempo
    alarm-clock             despertador alarme reloj alarma
    timer                   cronometro tempo temporizador tiempo
    hourglass               ampulheta tempo espera reloj arena
    calendar                calendario data agenda fecha
    calendar-days           calendario dias agenda
    calendar-check          calendario pronto dia listo
    calendar-clock          calendario hora prazo relogio reloj plazo
    circle-dashed           circulo tracejado discontinuo
    circle-dot              circulo ponto punto
    circle-pause            pausa pausar circulo pausado
    loader                  carregando cargando espera
    sunrise                 amanhecer nascer sol manha amanecer manana
    sunset                  entardecer por sol tarde atardecer
    moon                    lua noite luna noche
    bed                     cama dormir sono sueno descanso

    briefcase               maleta pasta trabalho maletin trabajo
    school                  escola escuela colegio
    presentation            apresentacao quadro lousa presentacion pizarra
    calculator              calculadora conta cuentas
    percent                 porcentagem por cento desconto porcentaje por ciento descuento
    ruler                   regua medida regla
    ruler-dimension-line    regua medida tamanho regla tamano
    signature               assinatura firma
    stamp                   carimbo sello
    glasses                 oculos gafas lentes anteojos
    languages               idiomas linguas traducao traduccion lenguas traduzir
    laptop                  notebook computador portatil ordenador computadora
    wrench                  chave ferramenta consertar llave herramienta reparar
    tool-case               caixa ferramentas caja herramientas

    brightness              brilho luz sol brillo
    sun-dim                 sol fraco brilho brillo tenue clima tempo tiempo
    sun-medium              sol medio brilho brillo clima tempo tiempo
    sun-moon                sol lua luna dia noite noche
    lightbulb-off           lampada apagada luz bombilla
    lamp                    abajur luminaria luz lampara
    lamp-desk               luminaria mesa luz lampara escritorio
    contrast                contraste
    wifi                    wifi rede internet red sem fio
    wifi-medium             wifi sinal medio rede senal red
    wifi-weak               wifi sinal fraco rede senal debil red
    wifi-disconnected       wifi desconectado rede red
    wifi-off                wifi desligado rede apagado red
    wifi-cog                wifi configurar ajustes rede red
    bluetooth               bluetooth
    battery                 bateria pilha pila
    battery-low             bateria baixa fraca baja
    battery-medium          bateria media metade mitad
    battery-full            bateria cheia completa llena
    battery-charging        bateria carregando cargando
    battery-warning         bateria aviso alerta
    plug                    tomada plugue enchufe
    zap                     raio energia rapido rayo
    power                   ligar desligar energia encender apagar
    smartphone              celular telefone telefono movil
    tablet                  tablet leitor lector tableta
    monitor                 monitor tela computador pantalla
    tv                      televisao televisor television
    keyboard                teclado
    memory-stick            memoria ram chip
    hard-drive              disco memoria armazenamento almacenamiento
    printer                 impressora impresora imprimir
    headphones              fone ouvido audio auriculares musica
    volume-2                volume som alto volumen sonido
    volume-x                volume mudo silencio volumen sonido
    mic                     microfone voz microfono gravar grabar
    vibrate                 vibrar vibracao vibracion
    touchpad                toque painel tactil touch
    mouse-off               mouse desligado raton
    rotate-3d               girar rotacao rotacion
    rectangle-vertical      retangulo vertical retrato rectangulo
    fullscreen              tela cheia pantalla completa
    scan-text               digitalizar texto escanear leitura
    bell                    sino aviso notificacao campana notificacion
    bell-off                sino silencio desligado campana
    lock                    cadeado trancar bloquear candado
    key                     chave senha llave clave
    settings                configuracoes ajustes engrenagem configuracion engranaje
    settings-2              configuracoes ajustes controles configuracion
    sliders-vertical        controles ajustes deslizantes
    terminal                terminal comando console consola
    bug                     inseto erro defeito insecto bicho error
    blocks                  blocos plugin bloques complemento
    app-window              janela aplicativo ventana aplicacion
    panel-top               painel barra topo cima panel superior arriba
    panel-bottom            painel barra baixo rodape panel inferior abajo
    koreader                koreader leitor lector marca
    lumina                  lumina logo marca
    cloud                   nuvem nube clima tempo tiempo
    cloud-download          nuvem baixar nube descargar
    cloud-upload            nuvem enviar nube subir
    cloud-off               nuvem desligada nube apagada
    download                baixar descargar
    upload                  enviar subir
    save                    salvar disquete guardar
    send                    enviar aviao papel avion
    share-2                 compartilhar compartir
    link                    link ligacao corrente enlace cadena
    globe                   globo mundo internet idioma
    globe-lock              globo cadeado seguro mundo candado
    rss                     rss noticias feed
    mail                    carta email correio envelope correo sobre

    type                    texto letra fonte tipo fuente
    type-outline            texto letra contorno fonte fuente
    a-large-small           tamanho letra fonte tamano fuente
    case-sensitive          maiusculas minusculas letra mayusculas
    text-initial            letra inicial capitular capital
    underline               sublinhado subrayado
    strikethrough           riscado tachado
    line-squiggle           linha rabisco linea garabato
    text-align-start        alinhar esquerda alinear izquierda texto
    text-align-center       alinhar centro centralizar alinear texto
    text-align-justify      justificar alinhar alinear texto
    wrap-text               quebra linha texto linea
    space                   espaco espacio
    text-search             texto buscar procurar lupa
    columns-2               colunas columnas duas dos
    clipboard               prancheta portapapeles
    clipboard-list          prancheta lista portapapeles tarefas tareas
    clipboard-paste         colar prancheta pegar portapapeles
    files                   arquivos copiar archivos
    copy                    copiar copia duplicar
    scissors                tesoura cortar recortar tijeras
    eye                     olho ver mostrar ojo
    eye-off                 olho esconder ocultar ojo
    thumbs-up               positivo joinha polegar gostar pulgar gusta
    shapes                  formas figuras geometria
    play                    tocar iniciar reproduzir reproducir
    pause                   pausa pausar
    plus                    mais adicionar somar mas agregar anadir
    minus                   menos subtrair restar
    x                       fechar cancelar cerrar xis
    check                   certo pronto confirmar listo correcto
    circle-plus             circulo mais adicionar mas agregar
    circle-check            circulo certo pronto listo
    square                  quadrado caixa cuadrado
    square-check            quadrado certo marcado cuadrado
    square-plus             quadrado mais adicionar cuadrado mas
    square-minus            quadrado menos remover cuadrado quitar
    square-dot              quadrado ponto selecionado cuadrado punto
    square-round-corner     quadrado canto arredondado cuadrado esquina redondeada
    ban                     proibido bloqueado prohibido
    info                    informacao informacion sobre detalhes
    circle-question-mark    pergunta ajuda duvida pregunta ayuda interrogacao
    triangle-alert          aviso alerta perigo cuidado peligro triangulo
    trash-2                 lixeira lixo apagar excluir basura borrar papelera
    eraser                  borracha apagar borrar goma
    crop                    cortar recortar selecionar
    image                   imagem foto figura imagen
    more                    mais tres pontos opcoes mas puntos opciones
    ellipsis                reticencias tres pontos puntos suspensivos
    menu                    menu linhas lineas
    grip-vertical           arrastar pontos mover arrastrar
    hand                    mao palma mano
    arrow-left              seta esquerda voltar flecha izquierda volver
    arrow-right             seta direita avancar flecha derecha proximo siguiente
    arrow-up                seta cima subir flecha arriba
    arrow-down              seta baixo descer flecha abajo bajar
    arrow-up-down           seta cima baixo flecha arriba abajo
    chevron-left            seta esquerda anterior flecha izquierda
    chevron-right           seta direita proximo flecha derecha
    chevron-up              seta cima flecha arriba
    chevron-down            seta baixo flecha abajo
    corner-down-left        seta voltar enter flecha retorno
    undo                    desfazer voltar deshacer
    redo-2                  refazer rehacer
    rotate-ccw              girar esquerda reiniciar rotar izquierda
    rotate-cw               girar direita rotar derecha
    refresh-cw              atualizar recarregar sincronizar actualizar recargar
    enter                   entrar entrada
    square-arrow-right-exit sair saida salir salida
    file-output             arquivo exportar archivo saida salida
    log-out                 sair desconectar salir
    door-open               porta aberta sair puerta abierta salir
    maximize                maximizar aumentar ampliar
    minimize                minimizar diminuir reducir
    expand                  expandir ampliar
    zoom-in                 aumentar ampliar lupa acercar
    zoom-out                diminuir afastar lupa alejar
    sparkles                brilhos estrelas magia destellos estrellas novidade
    paintbrush              pincel pintar brocha
    brush                   pincel escova pintar cepillo
    swatch-book             amostras cores catalogo muestras colores tema
    pin                     alfinete tachinha fixar chincheta fijar
    map-pin                 lugar local mapa marcador ubicacion

    cat                     gato gata felino
    dog                     cachorro cao perro
    bird                    passaro ave pajaro
    fish                    peixe pez pescado
    rabbit                  coelho conejo
    squirrel                esquilo ardilla
    turtle                  tartaruga tortuga
    panda                   panda urso oso
    snail                   caracol lesma lento
    worm                    minhoca verme gusano lombriz
    shell                   concha caracola mar
    leaf                    folha hoja planta
    flower                  flor
    flower-2                flor vaso planta
    clover                  trevo sorte trebol suerte
    wheat                   trigo espiga
    trees                   arvores floresta bosque arboles mata
    tree-pine               pinheiro arvore pino arbol natal navidad
    tree-palm               palmeira coqueiro praia palmera playa
    mountain                montanha montana
    mountain-snow           montanha neve montana nieve
    waves                   ondas mar agua olas
    snowflake               neve floco frio inverno nieve copo invierno clima tempo tiempo
    umbrella                guarda chuva paraguas lluvia clima tempo tiempo
    wind                    vento viento clima tempo tiempo
    droplets                gotas agua
    cloud-sun               nuvem sol nube tempo clima
    cloud-rain              nuvem chuva nube lluvia clima tempo tiempo
    cloud-snow              nuvem neve nube nieve clima tempo tiempo
    cloud-lightning         nuvem raio tempestade trovao nube rayo tormenta clima tempo tiempo
    cloud-fog               nuvem neblina nevoa nube niebla clima tempo tiempo

    sofa                    sofa sala sillon
    armchair                poltrona cadeira sillon butaca
    bath                    banheira banho banera bano
    bed-double              cama casal quarto matrimonio dormitorio
    refrigerator            geladeira refrigerador nevera heladera
    utensils                talheres garfo faca comida cubiertos tenedor cuchillo restaurante
    coffee                  cafe xicara taza cha te
    beer                    cerveja chope cerveza
    milk                    leite leche
    soup                    sopa tigela caldo cuenco
    sandwich                sanduiche lanche bocadillo emparedado
    pizza                   pizza
    salad                   salada ensalada
    croissant               croissant pao pan padaria panaderia
    popcorn                 pipoca palomitas cinema cine
    cake                    bolo aniversario torta pastel cumpleanos
    ice-cream-cone          sorvete casquinha helado cono
    candy                   bala doce caramelo dulce
    lollipop                pirulito doce paleta dulce chupeta
    apple                   maca fruta manzana
    cherry                  cereja fruta cereza

    plane                   aviao voo viagem avion vuelo viaje
    ship                    navio barco buque
    sailboat                veleiro barco vela velero
    kayak                   caiaque canoa remo
    train-front             trem metro tren
    bus                     onibus autobus colectivo
    bike                    bicicleta
    footprints              pegadas passos caminhada huellas pasos caminar
    luggage                 mala bagagem viagem maleta equipaje viaje
    map                     mapa
    map-pinned              mapa lugar local alfinete ubicacion
    compass                 bussola brujula direcao direccion
    earth                   terra planeta mundo tierra
    signpost                placa caminho sinal letrero camino
    binoculars              binoculo prismaticos observar
    tent                    barraca acampamento tenda carpa campamento
    hotel                   hotel hospedagem hospedaje
    hospital                hospital saude salud
    factory                 fabrica industria
    building                predio edificio
    shopping-cart           carrinho compras carrito

    smile                   sorriso feliz sonrisa rosto cara
    meh                     neutro indiferente rosto cara
    frown                   triste rosto cara
    annoyed                 irritado chateado molesto rosto cara
    angry                   bravo raiva zangado enojado rosto cara
    person-standing         pessoa pe persona corpo cuerpo
    persons-holding-hands   casal maos dadas amigos pareja manos
    hand-heart              mao coracao cuidado mano corazon doacao solidaridad solidariedade
    gamepad                 jogo controle videogame juego mando
    gamepad-2               jogo controle videogame juego mando
    joystick                jogo controle fliperama juego palanca
    puzzle                  quebra cabeca peca rompecabezas pieza
    chess-queen             dama rainha xadrez reina ajedrez
    club                    paus baralho cartas trebol baraja
    spade                   espadas baralho cartas picas baraja
    party-popper            festa comemoracao confete fiesta celebracion
    balloon                 balao bexiga festa globo fiesta
    gift                    presente regalo
    ticket                  ingresso bilhete entrada boleto cupom
    tickets                 ingressos bilhetes entradas boletos
    ferris-wheel            roda gigante parque rueda noria
    gem                     joia diamante gema pedra piedra preciosa
    piano                   piano teclas musica
    drum                    tambor bateria musica
    hand-metal              rock mao metal mano
    pickaxe                 picareta mineracao pico mineria
    galaxy                  galaxia espiral universo espaco espacio estrelas estrellas
    rectangle-goggles       oculos gafas realidade virtual realidad vr
    vault                   cofre caja fuerte banco roubo robo
    ship-wheel              leme timon volante navio barco navegar
    radio                   radio ondas transmissao transmision antena
    venus-and-mars          masculino feminino femenino genero sexo homem mulher hombre mujer
    hand-fist               punho mao fechada luta protesto puno mano lucha
    banknote                nota dinheiro cedula billete dinero rico
    virus                   virus germe germen doenca enfermedad pandemia
    bandage                 curativo atadura vendaje primeiros socorros primeros auxilios
    volcano                 vulcao volcan lava erupcao erupcion geologia
    person-running          pessoa correndo corrida corredor persona corriendo carrera
    person-swimming         pessoa nadando natacao nadador persona natacion piscina
    person-arms-spread      pessoa bracos abertos ioga yoga persona brazos abiertos
    boxing-glove            luva boxe luta guante boxeo lucha
    football                bola futebol pelota balon futbol
    basketball              bola basquete pelota baloncesto
    baseball                bola beisebol pelota beisbol
    tennis-ball             bola tenis pelota
    golf-ball               bola golfe pelota golf
    rugby-ball              bola futebol americano rugbi pelota rugby
    ice-hockey              hoquei gelo taco disco hockey hielo
    perfume-bottle          perfume frasco maquiagem beleza maquillaje belleza
    pen-tool                caneta bico pena tatuagem desenho pluma tatuaje
    spray-can               spray lata tinta grafite aerosol grafiti
    plant-pot               vaso planta maceta
    network                 rede arvore genealogica organograma red arbol
    star                    estrela estrella famoso favorito
    sticker                 adesivo figurinha pegatina
    beef                    carne bife churrasco
    cheese                  queijo queso
    bowl-chopsticks         tigela hashi pauzinhos macarrao cuenco palillos fideos sushi
    rocking-chair           cadeira balanco antiguidade silla mecedora antiguedad
    truck                   caminhao entrega camion reparto
    life-buoy               boia salva vidas ajuda socorro salvavidas ayuda
    dragon                  dragao dragon fantasia criatura monstro monstruo
    woman                   mulher mujer protagonista feminina femenina heroina rosto cara
    burst                   acao explosao impacto accion explosion golpe
    hero                    heroi super poder raio escudo heroe superheroe rayo
    wizard-hat              chapeu bruxa mago feiticeira sombrero bruja magia
    spell-book              livro magia feitico grimorio libro hechizo
    crystal-ball            bola cristal profecia destino futuro vidente adivinar
    knight                  cavaleiro elmo capacete caballero yelmo casco medieval
    dagger                  adaga punhal faca assassino daga punal cuchillo asesino
    katana                  katana espada samurai ninja
    devil                   demonio diabo chifres vilao diablo cuernos villano
    angel                   anjo asas aureola angel alas
    wolf                    lobo lobisomem hombre
    jolly-roger             pirata caveira ossos bandeira calavera huesos bandera
    kraken                  kraken polvo tentaculos monstro mar pulpo monstruo
    torii                   torii portal japao templo japon
    cowboy-hat              chapeu vaqueiro cauboi faroeste sombrero vaquero oeste
    handcuffs               algemas prisao preso esposas prision carcel
    user-round-star         pessoa estrela escolhido persona estrella elegido
    user-round-shield       pessoa escudo guarda protecao persona guardia proteccion
    chest                   bau tesouro cofre tesoro
    cactus                  cacto deserto cactus desierto
    stairs-arch             escada arco masmorra porao escalera mazmorra sotano
    bat                     morcego vampiro noite murcielago noche
    spider                  aranha teia arana
    butterfly               borboleta fada mariposa hada
    unicorn-head            unicornio cabeca cabeza
    horse-head              cavalo cabeca caballo cabeza
    owl                     coruja ave noite buho lechuza noche
    whale                   baleia mar ballena
    waves-shark-fin         tubarao barbatana mar ondas tiburon aleta olas
    fox-face-tail           raposa rabo zorro cola
    pumpkin                 abobora dia bruxas halloween calabaza
    candle-holder-lit       vela castical luz candelabro
    cauldron                caldeirao pocao bruxa caldero pocion bruja
    flask-round             frasco pocao alquimia garrafa pocion botella
    tombstone               lapide tumulo morte cemiterio lapida tumba muerte cementerio
    planet                  planeta aneis saturno espaco anillos espacio
    ufo                     disco voador nave alienigena ovni platillo volador
    face-alien              alienigena extraterrestre rosto cara
    astronaut-helmet        astronauta capacete espaco casco espacio
    helmet-diving           escafandro capacete mergulho submarino casco buceo
    anvil                   bigorna ferreiro forja yunque herrero
    chess-king              rei xadrez coroa rey ajedrez corona
    chess-rook              torre xadrez castelo ajedrez castillo
    brain-off               cerebro mente amnesia esquecer olvidar
    venn                    circulos conjuntos dois mundos paralelos dos
    repeat                  repetir ciclo loop voltar bucle volver
    yin-yang                yin yang equilibrio
    peace-sign              paz dedos mao amor mano
    key-round               chave segredo llave secreto
    heart-off               coracao riscado amor proibido corazon tachado prohibido
    gem-ring                anel alianca casamento joia anillo boda joya
    flower-lotus            flor lotus meditacao loto meditacion
    dress                   vestido roupa ropa
    hat-top                 cartola chapeu sombrero copa
    police-cap              quepe policia bone gorra
    houses                  casas vila cidade bairro pueblo ciudad barrio
    house-manor             casarao mansao casa mansion caseron
    road                    estrada caminho carretera camino viagem viaje
    route                   rota caminho jornada percurso ruta camino viaje
    chevrons-up             subir nivel setas cima flechas arriba
    zodiac-gemini           gemeos signo zodiaco gemelos geminis
    pram                    carrinho bebe cochecito
    bear-face               urso rosto oso cara
    elephant-face           elefante rosto cara
    frog-face               sapo ra rosto rana cara
    bee                     abelha mel abeja miel
    snowman                 boneco neve inverno natal muneco nieve invierno navidad
    lighthouse              farol mar costa faro
    windmill                moinho vento molino viento
    hot-air-balloon         balao viagem globo viaje
    tree-deciduous          arvore natureza arbol naturaleza
    tent-tree               barraca acampamento arvore tienda campamento arbol
    tornado                 tornado tempestade vento tormenta viento
    motorbike               moto motocicleta
    hiking-stick            trilha caminhada bastao cajado senderismo caminata baston
    roller-coaster          montanha russa parque diversao montana rusa diversion
    ice-skate               patins gelo patinacao patines hielo patinaje
    surfboard               prancha surfe praia tabla surf playa
    soccer-pitch            campo futebol cancha futbol
    playing-cards           cartas baralho jogo naipes baraja juego
    yarn-ball               novelo la trico croche ovillo lana tejer
    cup-saucer              xicara cha cafe pires taza te platillo
    cookie                  biscoito bolacha doce galleta dulce
    cupcake                 bolinho doce confeitaria magdalena dulce reposteria
    cocktail                coquetel drinque bebida copo taca copa
    sushi                   sushi comida japonesa peixe pescado
    mouth                   boca labios beijo beso
    high-heel               salto alto sapato zapato tacon
    tie-bow                 gravata borboleta laco corbata mono pajarita
    flashlight              lanterna luz linterna
    wallet                  carteira dinheiro cartera dinero
    mailbox                 correio caixa carta buzon correo
    magnet                  ima atracao iman atraccion
    paperclip               clipe anexo papel clip adjunto
]]

-- ── Finding ──
local MIN_SUBJECT = 3         -- letters a word of a subject has to have to count ("Home and food")

local entries, entries_in      -- entries_in: a title of theirs, which changes with the language

-- { { name, own = { word, ... }, stems = { ... }, subject = { ... } }, ... } in the order of the subjects.
local function read()
    local own, stems = {}, {}
    for line in WORDS:gmatch("[^\n]+") do
        local name, words = line:match("^%s*(%S+)%s+(.-)%s*$")
        if name then own[name] = words end
    end
    for _i, genre in ipairs(GenreIcons.words()) do
        local list = stems[genre.icon] or {}
        for word in genre.words:gmatch("%S+") do list[#list + 1] = word end
        stems[genre.icon] = list
    end
    local out = {}
    for _i, theme in ipairs(IconThemes.list()) do
        local subject = {}
        for word in Alphabet.key(theme.title):gmatch("[^%s%p]+") do
            if #word >= MIN_SUBJECT then subject[#subject + 1] = word end
        end
        for _j, name in ipairs(theme.names) do
            -- (at: the place of each word in its line, or in the name)
            local e = { name = name, own = {}, at = {}, stems = stems[name] or {}, subject = subject }
            for _k, line in ipairs({ own[name] or "", (name:gsub("%-", " ")) }) do
                local before = #e.own
                for word in line:gmatch("%S+") do e.own[#e.own + 1], e.at[#e.at + 1] = word, #e.own + 1 - before end
            end
            out[#out + 1] = e
        end
    end
    return out
end

local function starts(word, with) return word:sub(1, #with) == with end

-- How well a word that was typed fits an icon: 1 it is one of its words, 2 the start of one (or a plural of it), 3 only a
-- word of its subject; nil: it does not. Then which of its words it is: what the picture is comes first among them.
local function fit(e, typed)
    local best, at
    for i, word in ipairs(e.own) do
        if word == typed then return 1, e.at[i] end
        if not best and (starts(word, typed) or word .. "s" == typed or word .. "es" == typed) then best, at = 2, e.at[i] end
    end
    if best then return best, at end
    for _i, word in ipairs(e.stems) do
        local stem = word:match("^(.-)%*$")
        if starts(stem or word, typed) or (stem and starts(typed, stem)) then return 2, #e.own + 1 end
    end
    for _i, word in ipairs(e.subject) do if starts(word, typed) then return 3, 0 end end
    return nil
end

function IconWords.find(query)
    local typed = {}
    for word in Alphabet.key(query):gmatch("[^%s%p]+") do typed[#typed + 1] = word end
    if #typed == 0 then return {} end
    local title = IconThemes.list()[1].title
    if not entries or entries_in ~= title then entries, entries_in = read(), title end
    local found = {}
    for i, e in ipairs(entries) do
        local worst, places = 1, 0
        for _j, word in ipairs(typed) do
            local how, at = fit(e, word)
            if not how then worst = nil break end
            worst, places = math.max(worst, how), places + at
        end
        -- (a name with fewer parts is a plainer picture: "home" before "house-heart")
        local _name, parts = e.name:gsub("%-", "")
        if worst then found[#found + 1] = { name = e.name, fit = worst, places = places, parts = parts, i = i } end
    end
    table.sort(found, function(a, b)
        if a.fit ~= b.fit then return a.fit < b.fit end
        if a.places ~= b.places then return a.places < b.places end
        if a.parts ~= b.parts then return a.parts < b.parts end
        return a.i < b.i
    end)
    local out = {}
    for i, e in ipairs(found) do out[i] = e.name end
    return out
end

function IconWords.of(name) return ("\n" .. WORDS):match("\n%s*" .. name:gsub("%p", "%%%0") .. "%s+([^\n]+)") end

return IconWords
