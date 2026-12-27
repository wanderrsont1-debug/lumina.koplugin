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
-- fiction", "historical romance") goes above the ones made of one of them.
local WORDS = [[
    stethoscope         doenca cronica, doencas cronicas, enfermedades cronicas
    music               trilha sonora, trilhas sonoras
    flask-conical       investigacao cientifica, investigacion cientifica
    baby                infant*, crianca*, children, child, kids, ninos, juvenile fiction, juvenile nonfiction, juvenile, picture book*
    backpack            young adult*, juvenil, juvenis, juveniles, teen*, adolescen*, jovem adulto, jovens adultos, jovens, ya

    book-image          quadrinh*, hq, hqs, comic, comics, graphic novel*, romance grafico, novela grafica, novelas graficas, historieta*, tebeo*, gibi, gibis, cartoon*, super heroi*, superhero*
    origami             manga, mangas, anime, animes, light novel*, manhwa, manhua, japao, japones*, japan, japanese, japon
    cpu                 cyberpunk, ciberpunk
    cog                 steampunk
    orbit               space opera, opera espacial
    hourglass           viagem no tempo, viagens no tempo, time travel, viaje en el tiempo, viajes en el tiempo
    radiation           apocal*, posapocal*, postapocal*
    eye                 distop*, dystop*, utop*
    rocket              ficcao cientifica, science fiction, ciencia ficcion, sci fi, scifi, futurist*, alien, aliens, alienigena*, extraterrestre*
    bot                 robo, robos, robot*

    biohazard           zumbi*, zombi*
    moon-star           vampir*, lobisom*, werewol*, paranormal, sobrenatura*, supernatural, gotic*, gothic
    ghost               terror, horror, assombr*, fantasma*, ghost*, halloween
    siren               true crime, crime real, crimes reais, crimen real, crimenes reales
    venetian-mask       suspense, suspenso, thriller*, intriga
    hat-glasses         espiao, espioes, espion*, espia, espias, spy, spies
    fingerprint         policia*, crime*, crimen*, detetive*, detective*, noir, novela negra, investiga*, police, murder*, assassin*, mafia, hard boiled, sleuth*
    search-alert        misterio*, mystery, mysteries, enigma*

    amphora             mitolog*, mytholog*, mito, mitos, myth, myths, grecia, greece, roma antiga, ancient rome
    sword               espada e feiticaria, sword and sorcery, sword sorcery, alta fantasia, high fantasy, epic fantasy, fantasia epica, fantasia heroica, epico*, epica*, epopeia*, epopeya*
    castle              conto de fadas, contos de fadas, fairy tale*, fairytale*, cuento de hadas, cuentos de hadas, medieval*, idade media, middle ages, edad media, cavalaria, caballeria
    flame-kindling      folclor*, folklor*, lenda, lendas, legend, legends, leyenda*, fabula*, fable*
    wand-sparkles       fantas*, magia, magic, realismo magico, magical realism, bruxa*, bruxaria, bruja*, witch*, feitic*, hechic*, dragao, dragoes, dragon*, fada, fadas, hadas, fairies, wizard*

    scroll-text         romance historico, romances historicos, ficcao historica, historical, novela historica, ficcion historica
    flame               erotic*, erotism*, sensual*, hot
    rainbow             lgbt*, queer, gay, lesbic*, lesbian*, safico*, saphic, sapphic, transgen*, bissex*, bisex*
    rose                romance de epoca, romances de epoca, regencia, regency
    message-circle-heart relacionamento*, relationship*, relacoes, relaciones, casamento*, marriage, matrimonio, namoro, dating, wedding*
    mail                romance epistolar, romances epistolares
    flag                romance brasileiro, romances brasileiros
    book-open-text      romance de formacao, romance psicologico, romance filosofico, romance ingles, romance portugues, romance frances, romance americano, romance norte americano, romance russo, romance alemao, romance italiano, romance espanhol
    heart-handshake     romance*, romant*, amor, amores, love, new adult, chick lit

    guitar              rock, guitar*, violao, blues
    theater             teatr*, theat*, dramaturg*, performing arts, artes cenicas, artes escenicas, opera
    clapperboard        cinema*, cine, film, films, filme*, movie*, televis*, tv, roteiro*, screenplay*, animacao, animation, animacion
    dices               rpg, role playing, jogos de tabuleiro, board games, juegos de mesa
    chess-queen         xadrez, chess, ajedrez
    puzzle              passatempo*, pasatiempo*, quebra cabeca*, rompecabeza*, puzzle*, palavras cruzadas, crossword*, sudoku
    gamepad             jogo*, game, games, gaming, videojuego*, juego*, litrpg, gamelit
    toy-brick           brinquedo*, brincadeira*, toys, juguete*
    laugh               humor*, humour*, comed*, satir*, piada*, joke*, anedota*, chiste*
    drama               drama, dramas, dramatic*, tragedi*, traged*
    feather             poesi*, poet*, poem*, haicai*, haiku*, cordel, soneto*, sonnet*
    headphones          audiolivro*, audiobook*, audiolibro*
    podcast             podcast*
    mail                cartas, letters, epistol*, correspondenc*
    notebook-pen        diario, diarios, diary, diaries, journals
    notebook-text       conto*, cuento*, short stor*, cronica*, relato*, antolog*, antholog*, historias
    speech              discurso*, speech*, oratoria, retoric*, rhetoric, public speaking, entrevista*, interview*
    pen-line            ensaio*, essay*, ensayo*, critica literaria, literary criticism, escrita, escritura, writing, redacao, redaccion
    user-round-pen      biogra*, autobiogra*, memoir*, memoria, memorias, testemunho*, testimon*

    chess-knight        faroeste*, western, westerns, velho oeste, viejo oeste, cowboy*
    axe                 viking*, norse
    pyramid             egit*, egip*, egypt*, arqueolog*, archaeolog*, archeolog*, antiguidade*, antiguedad*, ancient, maias, mayas, incas, astecas, aztecas
    anchor              pirata*, pirate*, nautic*, naval, maritim*, marinh*, sea stories
    tent                sobrevivenc*, supervivenc*, surviv*, acampamento*, campamento*, camping, outdoor*, trilha*
    bomb                guerra mundial, guerras mundiais, guerras mundiales, segunda guerra, primeira guerra, primera guerra, world war*
    swords              guerra*, war, wars, warfare, batalha*, batalla*, belico*, belica*, belici*
    shield              militar*, military, exercito, ejercito, army
    crown               realeza, royal*, monarqu*, monarch*, rainha*, reina, reinas, queens, kings

    hands-folded        espirit*, spiritual*, spirit, mind spirit, body, corpo, meditac*, meditat*, mindfulness, yoga, ioga, oracao, oracoes, oracion*, prayer*, devocion*, devotion*, budis*, buddh*, zen, hindu*, tao, taoism*
    sun-moon            astrolog*, horoscop*, tarot, taro, esoter*, ocult*, occult*, wicca, mistic*, mystic*
    mosque              islam*, muculman*, musulman*, muslim*, alcorao, coran, quran
    cross               biblia*, bible*, biblic*, cristian*, christian*, crista, cristao, cristaos, evangel*, jesus, catolic*, catholic*, teolog*, theolog*, gospel
    church              relig*, igreja*, iglesia*, church*, fe, faith

    piggy-bank          financ*, finanz*, dinheiro, dinero, money, investiment*, investing, investment*, inversion*
    calculator          contab*, accounting
    coins               criptomoeda*, criptomoneda*, crypto*, bitcoin, blockchain
    megaphone           marketing, publicidad*, propaganda, advertising, vendas, ventas, sales, comunicac*, communication*
    handshake           lideranca, liderazgo, leadership, negociac*, negotiat*, gestao, gestion, management, administrac*
    briefcase-business  negocio*, business, empreend*, emprend*, entrepreneur*, empresa*, carreira*, carrera*, career*, startup*, trabalho, trabajo
    chart-line          econom*, mercado*
    target              produtividad*, productividad, productivity, organizac*, estrateg*, strateg*
    hand-heart          direitos humanos, derechos humanos, human rights, voluntari*, caridade, charity
    gavel               direito*, derecho*, law, laws, legal, juridic*, leis, leyes, advoca*, abogad*
    vote                politi*, eleic*, eleccion*, democra*, governo*, gobierno*, government*, geopoliti*, comunis*, communis*, socialis*, capitalis*, marxis*, anarquis*, fascis*
    venus               feminis*, mulher*, mujer*, women*, woman
    mars                masculin*
    heart-crack         luto, duelo, grief, morte, muerte, death
    accessibility       deficienc*, disabil*, discapac*, autis*, acessibilidad*, accesibilidad*
    sprout              autoajuda, auto ajuda, self help, autoayuda, auto ayuda, superacao, superacion, desenvolvimento pessoal, desarrollo personal, personal development, crescimento pessoal, crecimiento personal, personal growth, self improvement, motivac*, motivat*, habito*, habits, inspirac*, inspirat*
    house-heart         famil*, parenting, maternidad*, paternidad*, gravidez, embarazo, pregnan*, criacao de filhos, crianza

    brain-circuit       inteligencia artificial, artificial intelligence, machine learning, deep learning, aprendizado de maquina, ia
    database            banco de dados, bancos de dados, bases de datos, base de datos, database*, data science, ciencia de dados, ciencia de datos, big data
    lock                hacker*, hacking, seguranca da informacao, ciberseguranca, ciberseguridad, cybersecurity
    code                programac*, programming, software, javascript, python, web
    laptop              computa*, computer*, informatic*, internet
    drafting-compass    engenhari*, engineer*, ingenier*
    cpu                 tecnolog*, technolog*, eletronic*, electronic*
    brain               psicolog*, psycholog*, psiqu*, psychiatr*, psican*, psicoan*, psychoan*, neuro*, mente, mental, mind, comportament*
    lightbulb           filosof*, philosoph*, etica, ethic*, logica, logic, estoic*, stoic*
    columns-4           classicos, classicas, clasicos, clasicas, classics

    chef-hat            culinari*, cook*, receita*, receta*, recipe*, cozinh*, cocina*, gastronom*, comida*, food
    cake                confeit*, sobremesa*, dessert*, postre*, reposteria, baking
    wine                vinho*, vino, vinos, wine*, bebida*, drinks, beverage*, coquet*, cocktail*
    beer                cerveja*, cerveza*, beer*
    coffee              cafe, cafes, coffee
    apple               dieta*, diet*, nutric*, nutrit*, emagrec*, adelgaz*, weight loss, alimentac*
    dumbbell            fitness, educacao fisica, educacion fisica, exercicio*, ejercicio*, exercise*, treino*, entrenamiento*, workout*, musculac*, corrida, running
    volleyball          futebol, futbol, football, soccer, basquete*, baloncesto, basketball, volei*, voleibol
    trophy              esport*, sport*, deport*, olimpi*, olympic*, artes marciais, artes marciales, martial arts
    heart-pulse         saude, salud, health*, bem estar, bienestar, wellness, wellbeing, well being, doenca*, enfermedad*
    stethoscope         medic*, enfermagem, enfermeria, enfermeir*, nursing, nurse*, odontolog*, farmac*, pharmac*

    plane               viage*, viaje*, travel*, turis*, touris*, aviac*, aviation
    map                 geogra*, mapa, mapas, maps, atlas, cartogra*
    recycle             meio ambiente, medio ambiente, environment*, ecolog*, climat*, clima, climate, sustentab*, sostenib*, sustainab*
    fishing-rod         pesca, pescaria, fishing
    dog                 cachorro*, caes, perro*, dogs
    cat                 gatos, cats
    bird                aves, passaros, pajaros, birds
    paw-print           animal*, animais, pets, mascota*, zoolog*, veterinari*, wildlife, fauna
    shovel              jardin*, jardim, garden*, horta, hortas, huerto*, paisagis*, paisajis*
    tractor             agricult*, agro*, farm, farming, pecuaria, ganaderia
    mountain            montanh*, montan*, mountain*, alpinis*, escalada, climbing
    leaf                natureza, naturaleza, nature, historia natural, natural history, planta*, plants, botanic*, botany

    languages           idioma*, language*, lingua, linguas, lingui*, lengua, lenguas, gramatica*, grammar, latim, ingles
    camera              fotogra*, photogra*
    building-2          arquitet*, arquitect*, architect*, urbanis*, urban
    hammer              faca voce mesmo, hazlo tu mismo, diy, do it yourself, marcenaria, carpint*, woodwork*, home improvement, bricola*
    sofa                decorac*, decorat*, interiores, lar, hogar, house, home
    pencil-ruler        design*, diseno*
    spool               costura*, sewing, croche*, crochet*, ganchillo, trico*, knit*, bordado*, embroider*
    scissors            artesan*, craft*, manualidad*
    shirt               moda, modas, fashion, beleza, belleza, beauty
    music               music*, cancion*, songs, danca, dancas, danza, dance, ballet
    palette             historia da arte, historia del arte, art, arts, arte, artes, artist*, pintura*, painting*, desenho*, dibujo*, drawing*, ilustrac*, illustrat*, escultura*

    book-a              dicionari*, diccionari*, dictionar*, referenc*, enciclop*, encyclop*, glossari*, glosari*, almanaq*, almanac*, manual, manuais, manuales, handbook*
    newspaper           jornal*, journalis*, periodis*, reportage*, reportaje*, noticia*, news, current affairs, atualidades, actualidad, revista*, magazine*
    library-big         biblioteca*, bibliotecon*, libraries, library, bibliogra*
    school              didatic*, didactic*, textbook*, libros de texto, study aids, escola*, escuela*, school*, vestibular*, enem, concurso*
    graduation-cap      educac*, education*, ensino, ensenanza, teaching, pedagog*, universi*, academic*, estudo*, estudio*, study
    sigma               estatistic*, estadistic*, statistic*, algebra, calculo, calculus
    pi                  matemat*, math*, geometr*
    telescope           astronom*, astrofisic*, astrophysic*, cosmolog*, espaco, espacio, space, universo, universe
    atom                fisica, physic*, quantic*, cuantic*, quantum
    test-tube           quimic*, chemis*
    dna                 biolog*, genetic*, evoluc*, evolution*, life sciences
    microscope          pesquisa*, research, metodolog*, methodolog*, laborat*
    users-round         sociolog*, socia*, antropolog*, anthropolog*, sociedad*, society, cultur*, etnogra*, ciencias humanas, humanidades, humanities
    flask-conical       cienc*, cientific*, science*, scientific

    hands-folded        judai*, jewish
    bone                dinossauro*, dinosaur*
    train-front         trem, trens, trenes, trains, ferrovia*, ferrocarril*, railroad*, railway*
    ship                barco*, navio*, ships, boats
    car                 carro*, coches, cars, automov*, automoti*, transport*, motocic*, motorcycle*
    tree-pine           natal, christmas, navidad*
    compass             aventura*, adventur*, explorac*, exploration, acao, accion, action
    landmark            histor*, nazis*, holocaust*, escravidao, esclavitud, slavery, ditadura*, dictadura*, imperio
    sword               epic, epics
    earth               estrangeir*, extranjer*, foreign, mundo, world
    flag                brasil*, brazil*, nacional
    book-text           nao ficcao, no ficcion, nonfiction, non fiction
    book-open-text      literatur*, literari*, literary, ficcao, ficcion, fiction, novel*, narrativ*, contemporane*, contemporary, classic*, clasic*
    languages           english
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
