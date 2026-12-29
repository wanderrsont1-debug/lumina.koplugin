-- lumina/data/genre_icons.lua — Lumina
-- Which icon (icons/) stands for a genre. Genres are whatever the keywords of the books say (see genres.lua), in any
-- language and spelling, so they are told by the words in them: Portuguese, English and Spanish.
--
--   GenreIcons.of("Ficção científica")    "rocket" (always a name: a genre that is not known gets "tag")
--   GenreIcons.chosen(name)               the icon the user gave to that genre, as the picker gives it (see
--                                         ui/action_icon.lua), or nil
--   GenreIcons.choose(name, spec)         gives it one; nil: back to the one of `of`
--   GenreIcons.signature()                a text that changes with the chosen ones
--   GenreIcons.words()                    { { icon, words }, ... }, for the search of the icon picker (data/icon_words.lua);
--                                         "poet*" is the start of a word

local GenreIcons = {}

local UNKNOWN = "tag"

-- An icon, then what tells it, separated by commas: whole words, in lower case and without accents; "*" at the end is
-- for the start of a word. The first line that has something in the name is used: a genre made of two words ("science
-- fiction", "historical romance") goes above the ones made of one of them. An icon can have several lines, each in its place.
local WORDS = [[
    wizard-hat          escola de magia, escuela de magia, magic school*, academia de magia
    sword               sword sorcery, sword and sorcery
    wizard-hat          bruxa*, bruxo*, bruja*, brujo*, witch*, mago, magos, maga, magas, wizard*, feiticeir*, sorcer*
    wizard-hat          hechicer*
    chess-king          intriga politica, intrigas politicas, corte real, court intrigue
    database            oracle database*
    crystal-ball        profecia*, prophec*, oraculo*, oracle, oracles, vidente*, tarot, taro
    horse-head          horse rac*, corrida de cavalos, carreras de caballos
    earth               reino unido, united kingdom
    piggy-bank          tesouro direto
    gavel               pena de morte, pena de muerte, death penalty
    wand-sparkles       magic realism
    castle              contos de fada*, conto de fada*, fairy tale*, cuentos de hadas, cuento de hadas
    dragon              dragao, dragoes, dragon, dragons, dragones, wyvern*, kaiju
    woman               protagonista feminina, protagonistas femininas, protagonista femenina, female protagonist*
    woman               female lead*, strong female*, heroina*, heroine*, mulheres fortes
    user-round-star     escolhido, escolhida, chosen one*, elegido, elegida
    devil               vilao, viloes, villain*, villano*, demonio*, demon, demons, diabo*, devil*, inferno, hell, infierno
    devil               satan*
    yin-yang            anti heroi*, antiheroi*, anti hero*, antihero*, antiheroe*, morally grey, morally gray
    yin-yang            moralmente cinza, taois*
    hero                super heroi*, superheroi*, superhero*, super hero*, super poder*, superpoder*, superpower*, herois
    hero                heroi, heroes, heroe
    katana              samurai*, ninja*, shogun*
    dagger              assassinos, assassins, assassin, asesinos
    kraken              kraken, polvo*, octopus*, horror cosmico, terror cosmico, cosmic horror, lovecraft*, cthulhu
    angel               anjo*, angel, angels, angeles, nephilim
    jolly-roger         pirata*, pirate*, corsari*
    wolf                lobisom*, werewol*, lobo, lobos, wolf, wolves, hombre lobo, hombres lobo, licantrop*, shapeshift*
    cowboy-hat          faroeste*, western*, cowboy*, velho oeste
    handcuffs           prisao, prisoes, prison*, prision, sequestro*, kidnap*, secuestro*
    bat                 vampir*
    stairs-arch         masmorra*, dungeon*, mazmorra*
    butterfly           fada, fadas, fae, faerie*, fairies, hadas, borboleta*
    ufo                 invasao alien*, alien invasion*, ovni*, ufolog*
    face-alien          alien*, extraterr*, primeiro contato, first contact
    venn                mundos paralelos, parallel world*, universos paralelos, universo paralelo
    repeat              loop temporal, time loop*, bucle temporal
    cauldron            pocao, pocoes, potion*, pocion*
    flask-round         alquimi*, alchem*
    house-manor         casa assombrada, casas assombradas, haunted house*, mansao, mansoes
    chevrons-up         progression*, progressao, leveling
    brain-off           amnesia, perda de memoria, memory loss
    user-round-shield   guarda costas, bodyguard*, guardaespaldas
    venetian-mask       identidade secreta, secret identity
    zodiac-gemini       gemeos, gemeas, twins, gemelos, gemelas
    heart-off           amor proibido, forbidden love, amor prohibido
    houses              cidade pequena, small town*, pueblo pequeno
    pumpkin             halloween, dia das bruxas
    road                viagem de carro, road trip*
    dress               romance de epoca, romances de epoca, regencia, regency
    anvil               anoes, dwarves, dwarfs, enanos, ferreiro*, blacksmith*
    helmet-diving       submarin*, mergulho, buceo
    trophy              torneio*, tournament*, torneo*
    users-round         guilda*, guild, guilds
    owl                 coruja*, owl*, buho*
    fox-face-tail       raposa*, fox, foxes, zorro*
    spider              aranha*, spider*, arana*
    whale               baleia*, whale*, ballena*
    unicorn-head        unicornio*, unicorn*
    flower-lotus        budis*, buddhis*, meditac*
    skull               grimdark, necroman*, maldicao, maldicoes, curse, curses, maldicion*
    devil               submundo, underworld, inframundo
    infinity            imortalidade, imortais, immortal*, inmortal*
    swords              arena, arenas, duelo*, duel, duels
    person-running      fuga, fugas, escape, huida
    baby                baby, bebe, bebes, babies
    mountain-snow       expedicao, expedicoes, expedition*, expedicion*
    lightbulb           existencialis*, existentialis*
    shapes              absurdo, absurd, absurdis*
    rose                dark romance, romance dark, romance sombrio
    stethoscope         doenca cronica, doencas cronicas, enfermedades cronicas, fisioterap*, physical therapy
    stethoscope         physiotherap*, physician*
    music               trilha sonora, trilhas sonoras
    flask-conical       investigacao cientifica, investigacion cientifica
    person-standing     corpo humano, cuerpo humano, human body, anatom*, fisiolog*, physiolog*
    rocking-chair       antiguidades e colecion*, antiguedades y coleccion*, antiques, colecion*, coleccioni*
    rocking-chair       coleccionab*, collectible*, collecting
    map-pinned          roteiro de viagem, roteiros de viagem, guia de viagem, guias de viagem, guias de viaje, travel guide*
    globe               relacoes internacionais, relaciones internacionales, international relations, diplomac*
    globe               diplomat*, globaliza*
    clock               gestao do tempo, gestion del tiempo, time management, relogio*, relojes, watches
    list-checks         gestao de projeto*, gestion de proyecto*, project management, projetos, proyectos
    users               recursos humanos, human resources, rh, gestao de pessoas
    infinity            vida apos a morte, vida despues de la muerte, afterlife, life after death, reencarn*
    infinity            reincarn*, multivers*, ficcao especulativa, ficcion especulativa, speculative fiction
    bowl-chopsticks     culinaria japonesa, cozinha japonesa, comida japonesa, cocina japonesa, japanese cook*
    bowl-chopsticks     culinaria asiatica, comida asiatica, asian cook*, sushi, ramen
    hands-folded        religioes afro*, religiao afro*, umbanda, candomble, orixa*, quimbanda, santeria
    hand                libras, lingua de sinais, linguas de sinais, lengua de signos, lengua de senas, sign language
    hospital            sick lit, romance medico, medical romance*, hospital, hospitais, hospitales, hospitals
    hospital            cirurg*, cirug*, surger*, surgeon*
    signpost            livro jogo, livros jogos, libro juego, libros juego, librojuego*, gamebook*, choose your own
    signpost            escolha sua aventura, elige tu propia, interativ*, interactiv*
    moon                de ninar, canciones de cuna, bedtime, lullab*, sono, sleep, insonia, insomnio, insomnia, sonho
    moon                sonhos, sueno, suenos, dream, dreams
    a-large-small       alfabetiza*, literacy, alfabeto, alphabet, primeiras palavras, primeiras letras
    a-large-small       primeiros leitores, primeros lectores, early reader*, beginning reader*
    paintbrush          colorir, coloring, colouring, colorear
    sticker             adesivos, sticker*, figurinha*, pegatina*
    gamepad             esports, e sports
    spade               magic trick*, truques de magica, trucos de magia, ilusionis*
    baby                infant*, crianca*, children, child, kids, ninos, juvenile fiction, juvenile nonfiction
    baby                juvenile, picture book*, toddler*, pop up, livro ilustrado
    baby                livros ilustrados, libros ilustrados
    backpack            young adult*, juvenil, juvenis, juveniles, teen*, adolescen*, jovem adulto, jovens adultos
    backpack            jovens, ya, middle grade, tween*, coming of age, bildungsroman, amadurecimento

    rainbow             yaoi, bl, boys love, shounen ai, shonen ai, yuri, gl, girls love, shoujo ai, danmei
    door-open           isekai, portal fantasy, fantasia de portal, outros mundos, otherworld*
    book-image          quadrinh*, hq, hqs, comic, comics, graphic novel*, romance grafico, novela grafica
    book-image          novelas graficas, historieta*, tebeo*, gibi, gibis, cartoon*
    book-image          webcomic*
    rainbow             omegaverse
    heart-handshake     harem reverso, reverse harem
    origami             manga, mangas, anime, animes, light novel*, manhwa, manhua
    origami             shounen, shonen, shoujo, shojo, seinen, josei, kodomo*, doujin*, donghua, webtoon*
    origami             web novel*, webnovel*, harem, ecchi, origami
    swords              wuxia, xianxia, xuanhuan, murim
    cpu                 cyberpunk, ciberpunk
    cog                 steampunk, dieselpunk
    leaf                solarpunk
    dna                 biopunk
    rectangle-goggles   realidade virtual, realidad virtual, virtual reality, realidade aumentada, augmented reality
    rectangle-goggles   metavers*
    history             ucroni*, uchroni*, historia alternativa, historias alternativas, alternate histor*
    history             alternative histor*
    orbit               space opera, opera espacial
    hourglass           viagem no tempo, viagens no tempo, time travel, viaje en el tiempo, viajes en el tiempo
    radiation           apocal*, posapocal*, postapocal*
    eye                 distop*, dystop*, utop*
    rocket              ficcao cientifica, science fiction, ciencia ficcion, sci fi, scifi, futurist*, alien, aliens
    rocket              alienigena*, extraterrestr*, ufo, ufos, ovni, ovnis
    rocket              primer contacto, clones, clonagem, interplanet*, interestelar*, interstellar
    bot                 robo, robos, robot*, mecha

    skull               serial killer*, assassino em serie, assassinos em serie, asesino en serie, asesinos en serie
    skull               psicopat*, psychopath*, slasher, splatter, gore, creepypasta*, demonic
    skull               exorcis*, possessao, posesion, possession, serial murder*
    moon-star           paranormal, sobrenatura*, supernatural, gotic*, gothic, metamorfo
    moon-star           metamorfos, shifter*
    ghost               terror, horror, assombr*, fantasma*, ghost*, haunted, monstro*, monstruo*, monster*
    ghost               criatura*, creature*
    siren               true crime, crime real, crimes reais, crimen real, crimenes reales
    siren               prisiones, prison, prisons, carcel*, carcere*, bombeiro*, bombero*, firefight*
    siren               seguranca publica, seguridad publica, public safety, emergencia*
    scale               thriller juridico, thriller legal, legal thriller*, legal stor*, suspense juridico, tribunal
    scale               tribunais, tribunales, courtroom
    vault               roubo*, assalto*, heist*, robbery, robberies, ladrao, ladroes, ladron*, thief, thieves, atraco*
    venetian-mask       suspense, suspenso, thriller*, intriga
    hat-glasses         espiao, espioes, espion*, espia, espias, spy, spies, conspira*
    fingerprint         policia*, crime*, detetive*, detective*, noir, novela negra, investiga*, police, murder*
    fingerprint         assassin*, mafia, hard boiled, sleuth*, crimen*, crimin*, gangster*, gangue*, gangs, yakuza
    fingerprint         cartel, carteis, narcotraf*, desaparec*, whodunit*
    fingerprint         missing person*, missing child*
    search-alert        misterio*, mystery, mysteries, enigma*
    angry               vinganca, vingancas, venganza*, revenge, bullying

    amphora             mitolog*, mytholog*, mito, mitos, myth, myths, grecia, greece, roma antiga, ancient rome
    amphora             deuses, deusa, deusas, gods, goddess*, dioses, diosa, diosas, roma, rome, romanos, gladiador*
    amphora             gladiator*, ceramic*, pottery, olaria
    sword               espada e feiticaria, sword and sorcery, sword sorcery, alta fantasia, high fantasy
    sword               epic fantasy, fantasia epica, fantasia heroica, epico*, epica*, epopeia*, epopeya*
    castle              conto de fadas, contos de fadas, fairytale*
    castle              medieval*, idade media, middle ages, edad media, cavalaria, caballeria
    castle              escocia, escoces*, scottish, scotland, highland*, releitura*, retelling*
    bow-arrow           elfo*, elfa*, elf, elves, orc, orcs, duende*, gnomo*, goblin*, arqueir*, archer*, robin hood
    shell               sereia*, mermaid*, sirena, sirenas
    flame-kindling      folclor*, folklor*, lenda, lendas, legend, legends, leyenda*, fabula*, fable*
    wand-sparkles       fantas*, realismo magico, magical realism, bruxaria
    wand-sparkles       feitic*, hechic*, dragon*
    wand-sparkles       magico, magica, harry potter, hobbit*, dwarf*, terra media
    wand-sparkles       tierra media, middle earth

    scroll-text         romance historico, romances historicos, ficcao historica, historical, novela historica
    scroll-text         ficcion historica
    columns-4           romantismo, romanticismo, romanticism, modernis*, barroc*, baroque, arcadismo, simbolismo
    columns-4           symbolism, parnasian*, naturalismo, naturalism, realismo, realism, regionalis*
    ice-hockey          hoquei, hockey
    trophy              romance esportivo, romances esportivos, romance deportivo, sports romance*
    banknote            bilionario*, billionaire*, milionario*, millonario*, millionaire*, multimillonario*, ceo, ceos
    banknote            magnata*
    flame               erotic*, erotism*, sensual*, hot, hentai, bdsm, smut
    venus-and-mars      sexualid*, sexuality, sexo, sex, educacao sexual, educacion sexual, estudos de genero
    venus-and-mars      estudios de genero, gender studies, gender
    rainbow             lgbt*, queer, gay, lesbic*, lesbian*, safico*, saphic, sapphic, transgen*, bissex*, bisex*
    rose                romantas*
    heart-handshake     casamento arranjado, casamento por contrato, casamento de conveniencia, arranged marriage*
    heart-handshake     marriage of convenience, fake dating, namoro falso, segunda chance, second chance*
    heart-handshake     segunda oportunidad, slow burn, enemies to lovers, inimigos a amantes, inimigos para amantes
    heart-handshake     enemigos a amantes, friends to lovers, triangulo amoroso
    heart-handshake     love triangle*
    persons-holding-hands amizade*, amistad*, friendship*, amigos, friends
    message-circle-heart relacionamento*, relationship*, relacoes, relaciones
    message-circle-heart namoro, dating
    mail                romance epistolar, romances epistolares
    flag                romance brasileiro, romances brasileiros
    book-open-text      romance de formacao, romance psicologico, romance filosofico, romance ingles
    book-open-text      romance portugues, romance frances, romance americano, romance norte americano, romance russo
    book-open-text      romance alemao, romance italiano, romance espanhol
    heart-handshake     romance*, romant*, amor, amores, love, new adult, chick lit

    mic-vocal           rap, hip hop, canto, singing, karaoke, cantor, cantores, cantora*, singers, k pop, kpop
    hand-metal          heavy metal, metal, punk
    disc-3              jazz, soul, funk, disco, discos, vinil, vinyl, techno, dj, djs, reggae*, musica eletronica
    disc-3              musica electronica, electronic music
    drum                samba*, percuss*, bateria, maracatu*, afrobeat
    piano               piano*, pianis*
    guitar              rock, guitar*, violao, blues, mpb, bossa nova, sertanej*, flamenco
    theater             teatr*, theat*, dramaturg*, performing arts, artes cenicas, artes escenicas, opera, plays
    clapperboard        cinema*, cine, film, films, filme*, movie*, roteiro*, screenplay*, animacao, animation, animacion
    tv                  televis*, tv, streaming, youtube
    radio               radio, radios, radiodifus*
    spade               poker, poquer, baralho*, naipes, card game*, jogo de cartas, jogos de cartas, juegos de cartas
    dices               rpg, role playing, jogos de tabuleiro, board games, juegos de mesa
    chess-queen         xadrez, chess, ajedrez
    puzzle              passatempo*, pasatiempo*, quebra cabeca*, rompecabeza*, puzzle*, palavras cruzadas, crossword*
    puzzle              sudoku
    gamepad             jogo*, game, games, gaming, videojuego*, juego*, litrpg, gamelit
    toy-brick           brinquedo*, brincadeira*, toys, juguete*, lego, miniatura*, modelismo, maquete*, maqueta*
    laugh               humor*, humour*, comed*, satir*, piada*, joke*, anedota*, chiste*, parod*
    drama               drama, dramas, dramatic*, tragedi*, traged*
    quote               citacao, citacoes, quote, quotes, quotations, citas, frases, aforism*, aphoris*, proverb*, refran*
    coffee              slice of life, cotidiano, cotidiana, vida diaria, daily life, everyday life
    book-heart          fanfic*, fan fic*
    feather             poesi*, poet*, poem*, haicai*, haiku*, cordel, soneto*, sonnet*
    headphones          audiolivro*, audiobook*, audiolibro*
    podcast             podcast*
    mail                cartas, letters, epistol*, correspondenc*, selos, sellos, filatel*, philatel*
    notebook-pen        diario, diarios, diary, diaries, journals
    user-round-pen      historias reais, historia real, historias de vida, vidas reais, true stor*
    notebook-text       conto*, cuento*, short stor*, cronica*, relato*, antolog*, antholog*, historias
    speech              discurso*, speech*, oratoria, retoric*, rhetoric, public speaking, entrevista*, interview*
    pen-line            ensaio*, essay*, ensayo*, critica literaria, literary criticism, escrita, escritura, writing
    pen-line            redacao, redaccion, escritor*, writers
    user-round-pen      biogra*, autobiogra*, memoir*, memoria, memorias, testemunho*, testimon*
    star                celebridad*, celebrit*, famosos, fama, fame
    network             genealog*

    chess-knight        western, westerns, viejo oeste
    chess-knight        hipism*, hipic*, equestr*, equin*
    axe                 viking*, norse
    pyramid             egit*, egip*, egypt*, arqueolog*, archaeolog*, archeolog*, antiguidade*, antiguedad*, ancient
    pyramid             maias, mayas, incas, astecas, aztecas
    anchor              nautic*, naval, maritim*, marinh*, sea stories, naufrag*, shipwreck*, seafaring
    ship-wheel          navegac*, navegador*, descobriment*, descubrimient*, sailing, explorador*, explorer*
    footprints          caminhada*, caminata*, hiking, trekking, senderismo, peregrin*, pilgrim*, caminho de santiago
    footprints          camino de santiago
    tent                sobrevivenc*, supervivenc*, surviv*, acampamento*, campamento*, camping, outdoor*, trilha*
    bomb                guerra mundial, guerras mundiais, guerras mundiales, segunda guerra, primeira guerra
    bomb                primera guerra, world war*, terroris*
    swords              guerra*, war, wars, warfare, batalha*, batalla*, belico*, belica*, belici*
    shield              militar*, military, exercito, ejercito, army
    crown               realeza, royal*, monarqu*, monarch*, rainha*, reina, reinas, queens, kings, princesa*
    crown               princess*, principe, principes, prince, princes, nobreza, nobleza, nobility, aristocrac*

    person-arms-spread  yoga, ioga, pilates, alongament*, estiramient*, stretching
    hands-folded        espirit*, spiritual*, spirit, mind spirit, body, corpo, meditat*, mindfulness
    hands-folded        oracao, oracoes, oracion*, prayer*, devocion*, devotion*, buddh*, zen, hindu*, tao
    hands-folded        kardec*, milagre*, milagro*, miracle*, tora
    hands-folded        torah, cabala, kabbal*, talmud*, vedas
    sun-moon            astrolog*, horoscop*, esoter*, ocult*, occult*, wicca, mistic*, mystic*
    sun-moon            numerolog*, cristais, cristales, crystals, feng shui, reiki, chakra*, zodiac*, profec*
    sun-moon            xama*, shaman*, chaman*, pagan*, druid*
    mosque              islam*, muculman*, musulman*, muslim*, alcorao, coran, quran
    cross               biblia*, bible*, biblic*, cristian*, christian*, crista, cristao, cristaos, evangel*, jesus
    cross               catolic*, catholic*, teolog*, theolog*, gospel
    church              relig*, igreja*, iglesia*, church*, fe, faith, santos, saints, vatican*, papado

    umbrella            seguro, seguros, insurance
    key                 imoveis, imobiliari*, real estate, inmobiliari*, bienes raices
    trending-up         bolsa de valores, mercado de acoes, stock market*, stocks, trading, trader*, day trade
    piggy-bank          financ*, finanz*, dinheiro, dinero, money, investiment*, investing, investment*, inversion*
    piggy-bank          aposentad*, jubilac*, retirement, previdencia
    calculator          contab*, accounting, imposto*, impuesto*, tax, taxes, taxation, auditor*
    shopping-cart       e commerce, ecommerce, comercio eletronico, comercio electronico, varejo, retail*, consumo
    shopping-cart       consumis*, consumer*
    truck               logistic*, supply chain*, cadeia de suprimentos, cadena de suministro, comercio exterior
    coins               criptomoeda*, criptomoneda*, crypto*, bitcoin, blockchain, numismat*, moedas, monedas
    megaphone           marketing, publicidad*, propaganda, advertising, vendas, ventas, sales, comunicac*, communication*
    handshake           lideranca, liderazgo, leadership, negociac*, negotiat*, gestao, gestion, management, administrac*
    briefcase-business  negocio*, business, empreend*, emprend*, entrepreneur*, empresa*, carreira*, carrera*, career*
    briefcase-business  startup*, trabalho, trabajo
    chart-line          econom*, mercado*
    award               premio*, premiad*, award*, nobel, pulitzer, best seller*, bestseller*, sucesso, exito, success
    award               riqueza*, wealth, prosperidad*, prosperity
    sparkles            criatividad*, creatividad*, creativity, inovac*, innovac*, innovation*
    binoculars          futuro, future, futurolog*, tendencias, trends
    target              produtividad*, productividad, productivity, organizac*, estrateg*, strateg*
    hand-fist           racis*, antirracis*, antiracis*, ativis*, activis*, movimentos sociais, movimientos sociales
    hand-fist           social movement*, direitos civis, derechos civiles, civil rights, sindicat*, sindical*
    hand-fist           labor unions, protestos, protestas, protests, race relations, relacoes raciais
    hand-fist           relaciones raciales
    hand-coins          pobreza, poverty, desigualdad*, inequalit*, filantrop*, philanthrop*, ong, ongs, ngo, ngos
    hand-coins          fome, hambre
    ban                 censura, censorship, livros proibidos, libros prohibidos, banned books
    hand-heart          direitos humanos, derechos humanos, human rights, voluntari*, caridade, charity
    gavel               direito*, derecho*, law, laws, legal, juridic*, leis, leyes, advoca*, constituic*
    gavel               constituc*, constitution*
    vote                politi*, eleic*, eleccion*, democra*, governo*, gobierno*, government*, geopoliti*, comunis*
    vote                communis*, socialis*, capitalis*, marxis*, anarquis*, fascis*, nacionalis*, nationalis*
    vote                populis*, liberalis*, neoliberal*, conservadoris*, conservatis*, ideolog*, cidadania
    vote                ciudadania, citizenship, corrupc*, corruption
    venus               feminis*, mulher*, mujer*, women*, woman
    mars                masculin*
    heart-crack         luto, duelo, grief, adulterio, adultery, divorc*, infidelidad*
    heart-crack         infidelity, traicao, traicion, betrayal
    luggage             imigra*, immigra*, inmigra*, emigra*, migrac*, migrant*, migration*, refugiad*, refugee*
    luggage             exil*, diaspora*
    smile               felicidad*, happiness, alegria, joy, otimis*, optimis*
    life-buoy           vicio, vicios, addict*, adicc*, alcoolis*, alcoholis*, dependencia quimica, suicid*
    life-buoy           abuso de drogas, drug abuse, substance abuse, drug addiction
    archive             minimalis*, organizacao da casa, orden en casa, decluttering, tidying
    accessibility       deficienc*, disabil*, discapac*, autis*, acessibilidad*, accesibilidad*, sindrome de down
    accessibility       down syndrome
    sprout              autoajuda, auto ajuda, self help, autoayuda, auto ayuda, superacao, superacion
    sprout              desenvolvimento pessoal, desarrollo personal, personal development, crescimento pessoal
    sprout              crecimiento personal, personal growth, self improvement, motivac*, motivat*, habito*, habits
    sprout              inspirac*, inspirat*, autoconhec*, autoconoc*, self knowledge, self awareness, autoestima
    sprout              self esteem, autocuidado, self care, resilienc*, coaching, coach, pnl, autocontrol*, mindset
    house-heart         famil*, parenting, maternidad*, paternidad*, gravidez, embarazo, pregnan*, criacao de filhos
    house-heart         crianza, irmaos, irmas, hermanos, hermanas, siblings, sisters, brothers, orfao, orfaos
    house-heart         huerfan*, orphan*, adocao, adopcion, adoption, pais e filhos, padres e hijos, maes, madres
    house-heart         mothers, fathers, daughters

    brain-circuit       inteligencia artificial, artificial intelligence, machine learning, deep learning
    brain-circuit       aprendizado de maquina, ia
    database            banco de dados, bancos de dados, bases de datos, base de datos, database*, data science
    database            ciencia de dados, ciencia de datos, big data
    lock                hacker*, hacking, seguranca da informacao, ciberseguranca, ciberseguridad, cybersecurity
    code                programac*, programming, software, javascript, python, web
    laptop              computa*, computer*, informatic*, internet
    drafting-compass    engenhari*, engineer*, ingenier*
    cpu                 tecnolog*, technolog*, eletronic*, electronic*
    brain               psicolog*, psycholog*, psiqu*, psychiatr*, psican*, psicoan*, psychoan*, neuro*, mente, mental
    brain               mind, comportament*, ansiedad*, anxiety, depress*, estresse, estres, stress, burnout, tdah
    brain               adhd, bipolar*, transtorno*, trastorno*, hipno*, hypno*
    lightbulb           filosof*, philosoph*, etica, ethic*, logica, logic, estoic*, stoic*, ateis*, atheis*, agnostic*
    columns-4           classicos, classicas, clasicos, clasicas, classics

    salad               vegan*, vegetarian*, salada*, ensalada*, salad*
    beef                churrasc*, barbecue, bbq, asado*, parrilla*, grilling, carnes
    croissant           pao, paes, bread*, panific*, padaria*, panader*, bakery
    pizza               pizza*, massas, pasta, pastas
    cheese              queijo*, queso*, cheese*
    ice-cream-cone      sorvete*, helado*, ice cream*, gelato*
    candy               chocolat*, doces, dulces, candy, candies, bombons
    soup                sopa, sopas, soup*
    chef-hat            culinari*, cook*, receita*, receta*, recipe*, cozinh*, cocina*, gastronom*, comida*, food
    chef-hat            fermentac*, fermentation
    cake                confeit*, sobremesa*, dessert*, postre*, reposteria, baking, bolo, bolos, torta, tortas
    cake                tartas, cakes
    wine                vinho*, vino, vinos, wine*, bebida*, drinks, beverage*, coquet*, cocktail*
    beer                cerveja*, cerveza*, beer*
    coffee              cafe, cafes, coffee, cha, chas, tea, teas
    apple               dieta*, diet*, nutric*, nutrit*, emagrec*, adelgaz*, weight loss, alimentac*, low carb
    apple               cetogen*, keto, jejum, ayuno, fasting
    dumbbell            fitness, educacao fisica, educacion fisica, exercicio*, ejercicio*, exercise*, treino*
    dumbbell            entrenamiento*, workout*, musculac*, atividade fisica, atividades fisicas, actividad fisica
    dumbbell            physical activit*, physical fitness, physical education
    rugby-ball          futebol americano, futbol americano, american football, nfl, rugby
    football            futebol, futbol, football, soccer
    basketball          basquete*, baloncesto, basketball, nba
    baseball            beisebol, beisbol, baseball
    volleyball          volei*, voleibol, volleyball, handebol, handball, balonmano
    tennis-ball         tenis, tennis
    golf-ball           golfe, golf
    person-swimming     natac*, nadador*, swimming, swimmer*
    bike                ciclis*, cycling, biciclet*, bicycle*
    car                 corrida de carros, formula 1, formula um, formula one, f1, automobilis*, racing
    person-running      corrida, corredor*, running, runners, maraton*, marathon*, atletismo, triatlo*, triathlon*
    boxing-glove        boxe, boxeo, boxing, jiu jitsu, jiujitsu, judo, karate, kung fu, taekwondo, capoeira, mma
    boxing-glove        muay thai, wrestling, artes marciais, artes marciales, martial arts, lutas, luchas
    trophy              esport*, sport*, deport*, olimpi*, olympic*, skate, skateboard*
    virus               virus, virolog*, pandemi*, pandemic*, covid*, coronavirus, epidemi*, bacteria*, bacteriolog*
    virus               microbiolog*, imunolog*, inmunolog*, immunolog*
    syringe             vacina*, vacuna*, vaccin*
    bandage             primeiros socorros, primeros auxilios, first aid
    clover              homeopat*, fitoterap*, ervas, hierbas, herbal*, medicina alternativa, medicinas alternativas
    clover              alternative medicine, medicina natural, acupunt*, ayurved*
    pill                drogas, drugs, farmac*, pharmac*
    heart-pulse         saude, salud, health*, bem estar, bienestar, wellness, wellbeing, well being, doenca*
    heart-pulse         enfermedad*, cancer, oncolog*, cardiolog*, diabet*, alzheimer*, demencia*, dementia, menopaus*
    heart-pulse         envelhec*, envejec*, aging, ageing, velhice, vejez, longevidad*, longevity, massag*, masaj*
    stethoscope         medic*, enfermagem, enfermeria, enfermeir*, nursing, nurse*, odontolog*, pediatr*

    plane               viage*, viaje*, travel*, turis*, touris*, aviac*, aviation, aeronaut*, drones
    map                 geogra*, mapa, mapas, maps, atlas, cartogra*
    cloud-lightning     meteorolog*, weather, tempestade*, tormenta*, storms, furac*, huracan*, hurricane*, tornado*
    cloud-lightning     desastres naturais, desastres naturales, natural disaster*
    volcano             geolog*, geocienc*, vulcao, vulcoes, vulcan*, volcan*, terremoto*, earthquake*, mineral*
    volcano             rochas, rocks
    trees               florest*, forest*, selva*, jungle*, bosque*, arvore*, arbol*, trees, amazonia*, amazonic*
    recycle             meio ambiente, medio ambiente, environment*, ecolog*, climat*, clima, climate, sustentab*
    recycle             sostenib*, sustainab*
    fishing-rod         pesca, pescaria, fishing
    fish                peixe*, peces, fish, fishes, aquari*, tubarao, tubaroes, tiburon*, shark*
    fish                golfinho*, delfin*, dolphin*
    waves               ocean*, mar, mares, sea, seas, surf*, rios, rivers
    tree-palm           praia*, playa*, beach*, verao, verano, summer, ilha, ilhas, isla, islas, island*, tropica*
    tree-palm           caribe, caribbean
    snowflake           inverno, invierno, winter, neve, nieve, snow, esqui, skiing, snowboard*, antart*, antarct*
    snowflake           artico, arctic, polo sul, polo sur, polo norte, south pole, north pole
    dog                 cachorro*, caes, perro*, dogs
    cat                 gatos, cats
    bird                aves, passaros, pajaros, birds
    bug                 inset*, insect*, abelha*, abeja*, bees, beekeep*, apicultur*, borbolet*, maripos*, butterfl*
    bug                 formiga*, hormiga*, ants, entomolog*, aranhas, aranas, spiders
    turtle              repteis, reptil*, tartaruga*, tortuga*, turtle*, cobras, serpente*, serpiente*, snake*, lagart*
    rabbit              coelhos, conejo*, rabbit*, bunnies, pascoa, pascua, easter
    paw-print           animal*, animais, pets, mascota*, zoolog*, veterinari*, wildlife, fauna
    paw-print           ursos, osos, bears, elefante*, elephant*, primata*, primates
    plant-pot           bonsai*, suculent*, succulent*, cactos, cactus, houseplant*, plantas de interior
    flower              flor, flores, flower*, floricultur*, orquide*, orchid*, primavera
    shovel              jardin*, jardim, garden*, horta, hortas, huerto*, paisagis*, paisajis*
    tractor             agricult*, agro*, farm, farming, pecuaria, ganaderia
    mountain            montanh*, montan*, mountain*, alpinis*, escalada, climbing
    leaf                natureza, naturaleza, nature, historia natural, natural history, planta*, plants, botanic*
    leaf                botany, outono, otono, autumn, cogumelo*, mushroom*, fungos, fungi, sementes, semillas, seeds

    languages           idioma*, language*, lingua, linguas, lingui*, lengua, lenguas, gramatica*, grammar, latim, ingles
    camera              fotogra*, photogra*
    spray-can           grafite, graffiti, grafiti*, arte de rua, arte urbana, arte callejero, street art
    building-2          arquitet*, arquitect*, architect*, urbanis*, urban, cidades, ciudades, cities, metropol*
    building-2          mobilidade urbana, movilidad urbana
    hammer              faca voce mesmo, hazlo tu mismo, diy, do it yourself, marcenaria, carpint*, woodwork*
    hammer              home improvement, bricola*
    sofa                decorac*, decorat*, interiores, lar, hogar, house, home
    pencil-ruler        design*, diseno*
    spool               costura*, sewing, croche*, crochet*, ganchillo, trico*, knit*, bordado*, embroider*
    scissors            artesan*, craft*, manualidad*, papercraft*, scrapbook*, recortes
    shirt               moda, modas, fashion
    perfume-bottle      beleza, belleza, beauty, maquiag*, maquill*, makeup, make up, cosmetic*, perfum*, cabelo*
    perfume-bottle      cabello*, hair, skincare
    gem                 joia, joias, joya, joyas, joyeria, jewel*, pedras preciosas, piedras preciosas, gemas, gemstone*
    signature           caligraf*, calligraph*, lettering
    type                tipograf*, typograph*
    pen-tool            tatuag*, tatuaj*, tattoo*
    music               music*, cancion*, songs, danca, dancas, danza, dance, ballet
    palette             historia da arte, historia del arte, art, arts, arte, artes, artist*, pintura*, painting*
    palette             desenho*, dibujo*, drawing*, ilustrac*, illustrat*, escultura*

    book-a              dicionari*, diccionari*, dictionar*, referenc*, enciclop*, encyclop*, glossari*, glosari*
    book-a              almanaq*, almanac*, manual, manuais, manuales, handbook*, guia, guias, guide, guides, tutoria*
    book-a              passo a passo, paso a paso, how to
    circle-question-mark curiosidad*, trivia, quiz*, voce sabia, sabias que, did you know, recordes, records, guinness, facts
    calendar-days       agenda, agendas, planner*, calendario*, calendar*
    file-text           resumo, resumos, resumen, resumenes, summary, summaries
    newspaper           jornal*, journalis*, periodis*, reportage*, reportaje*, noticia*, news, current affairs
    newspaper           atualidades, actualidad, revista*, magazine*, desinformac*, misinformation, disinformation
    library-big         biblioteca*, bibliotecon*, libraries, library, bibliogra*, bibliofil*, livraria*, libreria*
    library-big         bookstore*, bookshop*, booksell*, livros sobre livros, books about books
    school              didatic*, didactic*, textbook*, libros de texto, study aids, escola*, escuela*, school*
    school              vestibular*, enem, concurso*, prova, provas, exame, exames, exam, exams, examen, examenes
    school              simulado*, apostila*, oab, test prep*, testes, tests
    graduation-cap      educac*, education*, ensino, ensenanza, teaching, pedagog*, universi*, academic*, estudo*
    graduation-cap      estudio*, study, tese, teses, tesis, thesis, dissertac*, dissertation*, monografia*, tcc
    graduation-cap      dark academia, college, campus
    sigma               estatistic*, estadistic*, statistic*, algebra, calculo, calculus
    pi                  matemat*, math*, geometr*
    telescope           astronom*, astrofisic*, astrophysic*, cosmolog*
    galaxy              espaco, espacio, space, universo, universe, galaxia*, galaxy, sistema solar, solar system
    galaxy              planetas, planets, estrelas, estrellas, stars, marte, lua, luna, moon, nasa, astronaut*
    atom                fisica, physic*, quantic*, cuantic*, quantum, nanotec*
    zap                 energia, energias, energy, eletricidad*, electricidad*, electricity, eletricista*, petroleo
    zap                 eletrica, electrica
    wrench              mecanic*, mechanic*, encanament*, plumbing, hidraulic*, manutenc*, mantenimient*, maintenance
    test-tube           quimic*, chemis*
    dna                 biolog*, genetic*, evoluc*, evolution*, life sciences, darwin*, biotec*
    microscope          pesquisa*, research, metodolog*, methodolog*, laborat*, forens*, toxicolog*
    users-round         sociolog*, socia*, antropolog*, anthropolog*, sociedad*, society, cultur*, etnogra*
    users-round         ciencias humanas, humanidades, humanities, indigen*, native american*, povos originarios
    users-round         pueblos originarios, afro*, african american*, negritud*, black authors, quilomb*, demograf*
    users-round         demograph*
    flask-conical       cienc*, cientific*, science*, scientific

    hands-folded        judai*, jewish, jews
    bone                dinossauro*, dinosaur*, prehistor*, pre histor*, paleont*, fossil*, fossei*, idade da pedra
    bone                edad de piedra, stone age
    train-front         trem, trens, trenes, trains, ferrovia*, ferrocarril*, railroad*, railway*
    ship                barco*, navio*, ships, boats
    car                 carro*, coches, cars, automov*, automoti*, transport*, motocic*, motorcycle*
    tree-pine           natal, christmas, navidad*, natalin*
    party-popper        feriado*, holiday*, festas, fiestas, aniversario*, cumpleanos, birthday*
    ferris-wheel        circo*, circus, recreac*, recreation, lazer, leisure, ocio
    compass             action adventure, acao e aventura, accion y aventura, accion aventura
    drafting-compass    resistencia dos materiais, resistencia de materiales, strength of materials
    crystal-ball        destino, destiny, fate, oracle*
    knight              cavaleir*, knight*, caballero*, templar*
    chest               tesouro*, treasure*, tesoro*
    cactus              deserto*, desert, deserts, desierto*
    tombstone           morte, death, muerte, cemiterio*, zumbi*, zombi*, mortos vivos
    planet              planeta*, planet*
    chess-king          reis, reino*, kingdom*
    chess-rook          torre, torres, tower, towers
    key-round           segredo*, secrets, secret, secreto*
    gem-ring            casamento*, wedding*, marriage*, noivado*, boda, bodas, matrimonio
    route               jornada*, quest, quests
    hat-top             vitorian*, victorian*
    hand-fist           rebeliao, rebelioes, rebellion*, rebelion*, resistencia
    bandage             trauma, traumas
    torii               japao, japan, japon, japones*, japanese
    horse-head          cavalo*, horse*, caballo*
    user                male protagonist*, male lead*, protagonista masculin*
    shield              soldado*, soldier*
    door-open           portal, portais, portals, portales
    stethoscope         medicos, medicas, doctors
    scale               advogad*, lawyer*, abogad*
    school              professor*, teacher*, profesor*
    dna                 mutante*, mutant*
    burst               acao, action, accion
    spell-book          magia, magic, sistema de magia
    compass             aventura*, adventur*, explorac*, exploration
    landmark            histor*, nazis*, holocaust*, escravidao, esclavitud, slavery, ditadura*, dictadura*, imperio
    landmark            colonial*, coloniza*, renasciment*, renacimient*, renaissance, revoluc*, revolution*, napole*
    landmark            museu*, museo*, museum*, idade moderna, edad moderna
    sword               epic, epics
    earth               estrangeir*, extranjer*, foreign, mundo, world
    flag                brasil*, brazil*, nacional, nordeste, sertao
    shapes              surreal*, absurdist*, nonsense, bizarr*, weird, insolit*, experimental*, vanguard*
    shapes              avant garde
    puzzle              hobby, hobbies, atividade*, actividades, activities
    book-copy           colecao, colecoes, coleccion, colecciones, collection*, coletanea*, trilog*, duolog*, saga
    book-copy           sagas, serie, series, box, box set*, obra completa, obras completas, complete works
    book-text           nao ficcao, no ficcion, nonfiction, non fiction
    book-open-text      literatur*, literari*, literary, ficcao, ficcion, fiction, novel*, narrativ*, contemporane*
    book-open-text      contemporary, classic*, clasic*, prosa, prose, autofic*, metafic*, alegori*, allegor*
    languages           english, portugues, portuguese, espanhol, espanol, spanish, frances, french, alemao, aleman
    languages           german, italiano, italian, russo, ruso, russian, chines, chino, chinese, coreano, korean
    languages           arabe, arabic, traducao, traduccion, translation*, bilingu*, esperanto
    earth               africa*, asia*, europ*, oriente, america latina, latin america, latinoameric*, america do sul
    earth               south america, portugal, espanha, espana, spain, franca, france, italia, italy, alemanha
    earth               alemania, germany, inglaterra, england, russia, rusia, china, coreia, corea, korea, india
    earth               mexico, argentina, estados unidos, united states, gra bretanha, gran bretana, great britain
    user                adulto, adultos, adult, adults
    book-open           leitura, lectura, reading, livro, livros, libro, libros, book, books, ebook, ebooks
]]

-- "Ficção Científica" → "ficcao cientifica". Only the letters of the three languages lose their accents. (Some books
-- write an accent as a character of its own, after the letter: U+0300 to U+036F.)
local PLAIN = {}
for plain, letters in pairs({
    a = "á à â ã ä Á À Â Ã Ä", e = "é è ê ë É È Ê Ë", i = "í ì î ï Í Ì Î Ï", o = "ó ò ô õ ö Ó Ò Ô Õ Ö",
    u = "ú ù û ü Ú Ù Û Ü", c = "ç Ç", n = "ñ Ñ",
}) do
    for letter in letters:gmatch("%S+") do PLAIN[letter] = plain end
end

local function plain(name)
    -- (a curly apostrophe or a long dash is a space, as the plain ones)
    local s = name:gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", ""):gsub("\226\128[\128-\191]", " "):gsub("[\195-\244][\128-\191]*", PLAIN):lower()
    return " " .. s:gsub("[%s%p]+", " "):gsub("^ ", ""):gsub(" $", "") .. " "
end

local rules, known = nil, {}

local function read()
    local out = {}
    for line in WORDS:gmatch("[^\n]+") do
        local icon, words = line:match("^%s*(%S+)%s+(.+)$")
        if icon then
            local rule = { icon = icon }
            for word in words:gmatch("[^,]+") do
                word = word:match("^%s*(.-)%s*$")
                -- (a name always starts and ends with a space)
                rule[#rule + 1] = " " .. (word:sub(-1) == "*" and word:sub(1, -2) or word .. " ")
            end
            out[#out + 1] = rule
        end
    end
    return out
end

function GenreIcons.of(name)
    if type(name) ~= "string" then return UNKNOWN end
    if known[name] then return known[name] end
    rules = rules or read()
    local text, icon = plain(name), UNKNOWN
    for _i, rule in ipairs(rules) do
        for _j, word in ipairs(rule) do
            if text:find(word, 1, true) then icon = rule.icon break end
        end
        if icon ~= UNKNOWN then break end
    end
    known[name] = icon
    return icon
end

-- ── The ones that were chosen: { [name in lower case] = spec } ──
local PREF = "genre_icons"

local function chosen()
    if not G_reader_settings then return {} end
    local t = require("lumina.data.prefs").get(PREF)
    return type(t) == "table" and t or {}
end

function GenreIcons.chosen(name)
    if type(name) ~= "string" then return nil end
    local spec = chosen()[require("lumina.data.names").lower(name)]
    return type(spec) == "string" and spec or nil
end

function GenreIcons.choose(name, spec)
    local out = {}
    for k, v in pairs(chosen()) do out[k] = v end
    out[require("lumina.data.names").lower(name)] = spec
    require("lumina.data.prefs").set(PREF, next(out) and out or nil)
end

function GenreIcons.signature()
    local out = {}
    for name, spec in pairs(chosen()) do out[#out + 1] = tostring(name) .. "=" .. tostring(spec) end
    table.sort(out)
    return table.concat(out, ",")
end

function GenreIcons.words()
    local out = {}
    for line in WORDS:gmatch("[^\n]+") do
        local icon, words = line:match("^%s*(%S+)%s+(.+)$")
        if icon then out[#out + 1] = { icon = icon, words = (words:gsub(",", " ")) } end
    end
    return out
end

-- Every icon that can come out of it, for the tests.
function GenreIcons.all()
    local out, seen = { UNKNOWN }, { [UNKNOWN] = true }
    for _i, rule in ipairs(read()) do
        if not seen[rule.icon] then
            seen[rule.icon] = true
            out[#out + 1] = rule.icon
        end
    end
    return out
end

return GenreIcons
