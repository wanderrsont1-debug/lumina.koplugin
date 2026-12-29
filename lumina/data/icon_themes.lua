-- lumina/data/icon_themes.lua — Lumina
-- The plugin's own icons (icons/) by subject, in the order in which the icon picker (ui/icon_picker.lua) shows them.
-- tests/icons_test.lua checks that each icon is here, once.
--
--   IconThemes.list()    { { title = "Books and reading", names = { "book", ... } }, ... }

local _ = require("lumina.i18n")

local THEMES = {
    { function() return _("Books and reading") end, [[
        book book-open book-open-text book-text book-marked book-open-check book-check book-dashed book-x book-lock
        book-heart book-user book-image book-type book-a book-headphones book-copy book-plus book-search
        my-books my-books-filled library-big square-library bookmark bookmark-plus bookmark-check highlight
        pencil pen-line square-pen notebook notebook-pen notebook-text notepad-text sticky-note message-square-text
        quote text-quote newspaper scroll-text file-text]] },
    { function() return _("Book genres") end, [[
        dragon woman burst hero wizard-hat spell-book crystal-ball knight dagger katana devil angel wolf
        jolly-roger kraken torii cowboy-hat handcuffs user-round-star user-round-shield chest cactus stairs-arch
        bat spider butterfly
        unicorn-head horse-head owl whale waves-shark-fin fox-face-tail pumpkin candle-holder-lit cauldron
        flask-round tombstone planet ufo face-alien astronaut-helmet helmet-diving anvil chess-king chess-rook
        brain-off venn repeat yin-yang peace-sign key-round heart-off gem-ring flower-lotus dress hat-top
        police-cap houses house-manor road route chevrons-up zodiac-gemini pram
        wand-sparkles sword swords castle axe bow-arrow flame-kindling amphora pyramid crown
        rocket orbit galaxy bot cpu cog radiation biohazard infinity rectangle-goggles
        ghost skull bone moon-star venetian-mask hat-glasses siren fingerprint search-alert bomb shield vault
        heart-handshake message-circle-heart heart-crack rose rainbow venus-and-mars origami chess-knight ship-wheel anchor
        laugh drama theater clapperboard film music guitar disc-3 mic-vocal podcast radio feather
        baby backpack toy-brick
        landmark scroll columns-4 omega user-round-pen users-round vote gavel scale megaphone speech hand-fist
        church cross mosque hands-folded sprout brain lightbulb house-heart venus mars accessibility
        piggy-bank coins banknote hand-coins handshake briefcase-business
        atom dna test-tube flask-conical microscope volcano telescope pi sigma code brain-circuit database
        stethoscope virus heart-pulse syringe bandage pill dumbbell biceps-flexed
        person-running person-swimming person-arms-spread boxing-glove volleyball football basketball baseball
        tennis-ball golf-ball
        rugby-ball ice-hockey
        chef-hat cooking-pot wine palette camera building-2 drafting-compass pencil-ruler hammer spool shirt perfume-bottle
        pen-tool spray-can
        paw-print shovel plant-pot tractor recycle fishing-rod car]] },
    { function() return _("Library and lists") end, [[
        home home-filled like like-filled star img-folder-fav img-folder-fav-filled user users tag tags
        folder folders folder-open folder-heart folder-plus folder-search network archive archive-restore inbox
        package layers
        gallery-horizontal-end gallery-vertical-end shelving-unit store warehouse
        grid grid-3x3 list layout-list layout-dashboard timeline list-checks list-ordered list-filter funnel adjust
        arrow-down-a-z arrow-down-wide-narrow arrow-up-wide-narrow search history dices shuffle]] },
    { function() return _("Time and goals") end, [[
        stats chart-line chart-area chart-pie trending-up target goal flag flame award trophy medal graduation-cap
        clock alarm-clock timer hourglass calendar calendar-days calendar-check calendar-clock
        circle-dashed circle-dot circle-pause loader sunrise sunset moon bed]] },
    { function() return _("Work and study") end, [[
        briefcase school presentation calculator percent ruler ruler-dimension-line signature stamp glasses
        languages laptop wrench
        tool-case]] },
    { function() return _("Device") end, [[
        brightness sun-dim sun-medium sun-moon lightbulb-off lamp lamp-desk contrast
        wifi wifi-medium wifi-weak wifi-disconnected wifi-off wifi-cog bluetooth
        battery battery-low battery-medium battery-full battery-charging battery-warning plug zap power
        smartphone tablet monitor tv keyboard memory-stick hard-drive printer headphones volume-2 volume-x mic vibrate
        touchpad mouse-off rotate-3d rectangle-vertical fullscreen scan-text
        bell bell-off lock key settings settings-2 sliders-vertical terminal bug
        blocks app-window panel-top panel-bottom koreader lumina
        cloud cloud-download cloud-upload cloud-off download upload save send share-2 link globe globe-lock rss mail]] },
    { function() return _("Text, buttons and arrows") end, [[
        type type-outline a-large-small case-sensitive text-initial underline strikethrough line-squiggle
        text-align-start text-align-center text-align-justify wrap-text space text-search
        columns-2 clipboard clipboard-list clipboard-paste files copy scissors sticker eye eye-off thumbs-up shapes
        play pause plus minus x check circle-plus circle-check square square-check square-plus square-minus square-dot
        square-round-corner
        ban info circle-question-mark triangle-alert trash-2 eraser crop image more ellipsis menu grip-vertical hand
        arrow-left arrow-right arrow-up arrow-down arrow-up-down chevron-left chevron-right chevron-up chevron-down
        corner-down-left undo redo-2 rotate-ccw rotate-cw refresh-cw enter square-arrow-right-exit file-output
        log-out door-open maximize minimize expand zoom-in zoom-out
        sparkles paintbrush brush swatch-book pin map-pin]] },
    { function() return _("Nature and weather") end, [[
        bear-face elephant-face frog-face bee snowman lighthouse windmill hot-air-balloon tree-deciduous
        tent-tree tornado motorbike hiking-stick roller-coaster ice-skate surfboard soccer-pitch playing-cards
        yarn-ball cup-saucer cookie cupcake cocktail sushi mouth high-heel tie-bow flashlight wallet mailbox
        magnet paperclip
        cat dog bird fish rabbit squirrel turtle panda snail worm shell
        leaf flower flower-2 clover wheat trees tree-pine tree-palm mountain mountain-snow waves
        snowflake umbrella wind droplets cloud-sun cloud-rain cloud-snow cloud-lightning cloud-fog]] },
    { function() return _("Home and food") end, [[
        sofa armchair rocking-chair bath bed-double refrigerator utensils coffee beer milk
        soup sandwich beef cheese bowl-chopsticks pizza salad croissant popcorn cake ice-cream-cone candy
        lollipop apple cherry]] },
    { function() return _("Places and travel") end, [[
        plane ship sailboat kayak train-front bus truck bike footprints luggage
        map map-pinned compass earth signpost life-buoy binoculars tent hotel hospital factory building shopping-cart]] },
    { function() return _("People and leisure") end, [[
        smile meh frown annoyed angry person-standing persons-holding-hands hand-heart
        gamepad gamepad-2 joystick puzzle chess-queen club spade
        party-popper balloon gift ticket tickets ferris-wheel gem piano drum hand-metal pickaxe]] },
}

local IconThemes = {}

function IconThemes.list()
    local out = {}
    for i, theme in ipairs(THEMES) do
        local names = {}
        for name in theme[2]:gmatch("%S+") do names[#names + 1] = name end
        out[i] = { title = theme[1](), names = names }
    end
    return out
end

return IconThemes
