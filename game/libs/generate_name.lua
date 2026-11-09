-- game/libs/generate_name.lua
local prefixes = {
    "Новый", "Старый", "Форт", "Озеро", "Река", "Гора", "Святой",
    'Ново', 'Старо', 'Велико', 'Тихо', 'Солнце', 'Луно', 'Звездо', 'Реко', 'Лесо', 'Каменно',
    'Холмо', 'Березо', 'Злато', 'Ясно', 'Красно', 'Древне', 'Верхо', 'Нижне', 'Средне', 'Светло',
    'Восточно', 'Западно', 'Северо', 'Южно', 'Горно', 'Долинно', 'Плоско', 'Высоко', 'Глубоко',
    'Мирно', 'Радостно', 'Счастливо', 'Славно', 'Могутно', 'Сильно', 'Крепко', 'Смело', 'Храбро',
    'Дивно', 'Чудно', 'Волшебно', 'Сказочно', 'Легендарно', 'Таинственно', 'Загадочно', 'Огне',
    'Снего', 'Льдо', 'Ветро', 'Тумано', 'Бело', 'Черно', 'Желто', 'Зелено', 'Сине', 'Фиолетово',
    'Розово', 'Оранжево', 'Серебряно', 'Золото', 'Бронзово', 'Медно', 'Железно', 'Стально',
    'Дремуче', 'Тайно', 'Свято', 'Чисто', 'Священно', 'Благодатно', 'Могучо', 'Величественно',
    'Громко', 'Тихо', 'Спокойно', 'Бурно', 'Стремительно', 'Медленно', 'Быстро', 'Легко', 'Тяжело',
    'Горячо', 'Холодно', 'Тепло', 'Прохладно', 'Сыро', 'Сухо', 'Светло', 'Темно', 'Ярко', 'Тускло',
    'Удивительно', 'Непостижимо', 'Необъятно', 'Безгранично', 'Беспредельно', 'Неизмеримо',
    'Несравненно', 'Неповторимо', 'Уникально', 'Исключительно', 'Ослепительно', 'Ослепляюще',
    'Освежающе', 'Оживляюще', 'Вдохновляюще', 'Ободряюще', 'Утешающе', 'Успокаивающе', 'Умиротворяюще',
    'Убаюкивающе', 'Укачивающе', 'Усыпляюще', 'Пробуждающе', 'Возрождающе', 'Обновляюще', 'Очищающе',
    'Озаряюще', 'Просветляюще', 'Пробуждающе', 'Воскрешающе', 'Возвышающе', 'Укрепляюще', 'Утверждающе',
    'Увеличивающе', 'Умножающе', 'Расширяюще', 'Углубляюще', 'Утончающе', 'Утолщающе', 'Укрупняюще',
    'Уменьшающе', 'Сокращающе', 'Сжимающе', 'Растягивающе', 'Сгибающе', 'Разгибающе', 'Вращающе',
    'Крутяще', 'Вертяще', 'Качающе', 'Трясуще', 'Дрожаще', 'Виляюще', 'Колеблюще', 'Колышаще',
    'Покачивающе', 'Потрясающе', 'Поражающе', 'Удивляюще', 'Изумляюще', 'Порабощающе', 'Покоряюще',
    'Подчиняюще', 'Управляюще', 'Направляюще', 'Ведующе', 'Владеюще', 'Обладающе', 'Храняще',
    'Сберегающе', 'Защищающе', 'Охраняюще', 'Оберегающе', 'Спасающе', 'Избавляюще', 'Освобождающе',
    'Выручающе', 'Вызволяюще', 'Высвобождающе', 'Выпускающе', 'Отпускающе', 'Открывающе', 'Закрывающе',
    'Запирающе', 'Отпирающе', 'Замыкающе', 'Размыкающе', 'Соединяюще', 'Разъединяюще', 'Сцепляюще',
    'Расцепляюще', 'Склеивающе', 'Разъединяюще', 'Скрепляюще', 'Ослабляюще', 'Усиливающе', 'Упрочняюще',
    'Разрушающе', 'Созидающе', 'Строяще', 'Воздвигающе', 'Возводяще', 'Создающе', 'Творяще', 'Рождающе',
    'Порождающе', 'Производяще', 'Изготовляюще', 'Созревающе', 'Развивающе', 'Улучшающе', 'Усовершенствующе',
    'Упрощающе', 'Усложняюще', 'Углубляюще', 'Расширяюще', 'Увеличивающе', 'Уменьшающе', 'Сокращающе',
    'Укорачивающе', 'Удлиняюще', 'Утолщающе', 'Утончающе', 'Уширяюще', 'Сужающе', 'Округляюще',
    'Выпрямляюще', 'Искривляюще', 'Сгибающе', 'Разгибающе', 'Скручивающе', 'Раскручивающе', 'Вращающе',
    'Крутяще', 'Вертяще', 'Качающе', 'Трясуще', 'Дрожаще', 'Виляюще', 'Колеблюще', 'Колышаще',
    'Покачивающе', 'Потрясающе', 'Поражающе', 'Удивляюще', 'Изумляюще', 'Порабощающе', 'Покоряюще',
    'Подчиняюще', 'Управляюще', 'Направляюще', 'Ведующе', 'Владеюще', 'Обладающе', 'Храняще',
    'Сберегающе', 'Защищающе', 'Охраняюще', 'Оберегающе', 'Спасающе', 'Избавляюще', 'Освобождающе',
    'Выручающе', 'Вызволяюще', 'Высвобождающе', 'Выпускающе', 'Отпускающе', 'Открывающе', 'Закрывающе',
    'Запирающе', 'Отпирающе', 'Замыкающе', 'Размыкающе', 'Соединяюще', 'Разъединяюще', 'Сцепляюще',
    'Расцепляюще', 'Склеивающе', 'Разъединяюще', 'Скрепляюще', 'Ослабляюще', 'Усиливающе', 'Упрочняюще',
    'Разрушающе', 'Созидающе', 'Строяще', 'Воздвигающе', 'Возводяще', 'Создающе', 'Творяще', 'Рождающе',
    'Порождающе', 'Производяще', 'Изготовляюще', 'Созревающе', 'Развивающе', 'Улучшающе', 'Усовершенствующе',
    'Упрощающе', 'Усложняюще', 'Углубляюще', 'Расширяюще', 'Увеличивающе', 'Уменьшающе', 'Сокращающе',
    'Укорачивающе', 'Удлиняюще', 'Утолщающе', 'Утончающе', 'Уширяюще', 'Сужающе', 'Округляюще',
    'Выпрямляюще', 'Искривляюще', 'Сгибающе', 'Разгибающе', 'Скручивающе', 'Раскручивающе', 'Вращающе',
    'Крутяще', 'Вертяще', 'Качающе', 'Трясуще', 'Дрожаще', 'Виляюще', 'Колеблюще', 'Колышаще',
    'Покачивающе', 'Потрясающе', 'Поражающе', 'Удивляюще', 'Изумляюще', 'Порабощающе', 'Покоряюще',
    'Подчиняюще', 'Управляюще', 'Направляюще', 'Ведующе', 'Владеюще', 'Обладающе', 'Храняще',
    'Сберегающе', 'Защищающе', 'Охраняюще', 'Оберегающе', 'Спасающе', 'Избавляюще', 'Освобождающе',
    'Выручающе', 'Вызволяюще', 'Высвобождающе', 'Выпускающе', 'Отпускающе', 'Открывающе', 'Закрывающе',
    'Запирающе', 'Отпирающе', 'Замыкающе', 'Размыкающе', 'Соединяюще', 'Разъединяюще', 'Сцепляюще',
    'Расцепляюще', 'Склеивающе', 'Разъединяюще', 'Скрепляюще', 'Ослабляюще', 'Усиливающе', 'Упрочняюще',
    'Разрушающе', 'Созидающе', 'Строяще', 'Воздвигающе', 'Возводяще', 'Создающе', 'Творяще', 'Рождающе',
    'Порождающе', 'Производяще', 'Изготовляюще', 'Созревающе', 'Развивающе', 'Улучшающе', 'Усовершенствующе',
    'Упрощающе', 'Усложняюще', "Взрывающе", "Гейский", "Миллионерский", "Зала", "Залапулька", "Монстр",
    "Рай", 'Чикатило', 'Сталинград', 'Ленинград', 'Киевская', 'Беспилотный', 'Воздушная', 'Майнкрафт',
    'сМир', 'неМир', 'Мир', 'НовыйМир', 'СтиморМир', 'Кэш', 'РКН', 'Вышибала', 'Тупа', 'Скелет',
    'Владыка', 'Царь', 'Король', 'Захватчик', 'Принцесса', 'Принц', 'Ма', 'Девушка', 'Машина', 'Жирный',
    'Трудолюбивый', 'Тим'
}

local suffixes = {
    "вилль", "бург", "тон", "форд", "хейвен", "порт", "сити",
    'град', 'поль', 'борск', 'дольск', 'горск', 'рецк', 'ярск', 'овск', 'ево', 'кино', 'славль',
    'земск', 'горск', 'доль', 'яр', 'мир', 'дар', 'свет', 'рай', 'луг', 'лес', 'берег', 'кремень',
    'камень', 'поле', 'гория', 'зеркалье', 'венец', 'озеро', 'речье', 'устье', 'край', 'власть',
    'воля', 'сила', 'мощь', 'вера', 'надежда', 'любовь', 'мудрость', 'свобода', 'единство',
    'начало', 'конец', 'путь', 'жизнь', 'смерть', 'вечность', 'союз', 'договор', 'мир', 'покой',
    'долина', 'гора', 'река', 'море', 'океан', 'остров', 'полуостров', 'залив', 'бухта', 'пролив',
    'водопад', 'вулкан', 'пустыня', 'степь', 'тайга', 'джунгли', 'саванна', 'тундра', 'лесостепь',
    'плато', 'холм', 'равнина', 'ущелье', 'каньон', 'пещера', 'скала', 'утес', 'обрыв', 'пропасть',
    'терра', 'залупа', 'стимор', 'церберус', "пулька", "пляж", "поляна","викинг","река","океан","пещера",
    "смерть",'хохол','парад','корабль','бомбанесса','сантер','шишика','лейзикс','Лейзикс','смертельно',
    'топь', 'ключ', 'исток', 'пристань', 'слобода', 'посад', 'стан', 'градъ', 'сечь', 'погост',
    'верфь', 'рубеж', 'форт', 'крепость', 'цитадель', 'бастион', 'редут', 'вал', 'ров', 'стена',
    'святость', 'благодать', 'чистота', 'ясность', 'светлость', 'радость', 'твердь', 'пустошь', 'риф', 'атолл',
    'демонов', 'ангелов', 'нежити', 'людей', 'лейзиск', 'хази', 'мей', 'параллепипид', 'зомби',
    'рынка', 'ма', 'колледж', 'школа', 'университет', 'общага', 'суини', 'союз', 'орава', 'крафт',
    'горье', 'ода', 'вассал', 'ярость'
}

local en_prefixes = {
    "New", "Old", "Fort", "Lake", "River", "Mount", "Saint", "Big", "Little", "Great",
    "Upper", "Lower", "Middle", "North", "South", "East", "West", "High", "Low", "Deep",
    "Wide", "Narrow", "Long", "Short", "Bright", "Dark", "Fair", "Grim", "Grey", "Black",
    "White", "Red", "Gold", "Silver", "Iron", "Steel", "Stone", "Wood", "Green", "Blue",
    "Purple", "Crimson", "Azure", "Emerald", "Ruby", "Diamond", "Crystal", "Glass", "Frost",
    "Snow", "Ice", "Storm", "Thunder", "Lightning", "Wind", "Cloud", "Sun", "Moon", "Star",
    "Sky", "Heaven", "Hell", "Holy", "Sacred", "Divine", "Cursed", "Damned", "Lost", "Hidden",
    "Secret", "Forgotten", "Ancient", "Eternal", "Endless", "Infinite", "Mighty", "Strong",
    "Brave", "Bold", "Swift", "Silent", "Loud", "Quiet", "Wild", "Fierce", "Calm", "Peaceful",
    "Happy", "Joyful", "Blessed", "Lucky", "Doomed", "Chaos", "Order", "Law", "Justice",
    "Truth", "Dream", "Nightmare", "Shadow", "Light", "Flame", "Ember", "Ash", "Smoke",
    "Mist", "Fog", "Rain", "Hail", "Dawn", "Dusk", "Twilight", "Midnight", "Noon", "Morning",
    "Evening", "Future", "Past", "Present", "Time", "Space", "Void", "Null", "Zero",
    "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten",
    "Neo", "Cyber", "Retro", "Synth", "Vapor", "Steam", "Diesel", "Atomic", "Nuclear",
    "Quantum", "Plasma", "Laser", "Nano", "Bio", "Techno", "Digital", "Analog", "Virtual",
    "Augmented", "Meta", "Alpha", "Beta", "Gamma", "Delta", "Omega", "Sigma", "Lambda",
    "Epsilon", "Zeta", "Eta", "Theta", "Iota", "Kappa", "Pi", "Rho", "Tau", "Phi", "Chi",
    "Psi", "Ultra", "Mega", "Hyper", "Super", "Turbo", "Giga", "Tera", "Peta", "Exa",
    "Omni", "Pan", "Poly", "Mono", "Uni", "Multi", "Auto", "Geo", "Hydro", "Pyro", "Aero",
    "Chrono", "Necro", "Socio", "Psycho", "Theo", "Anthropo", "Cosmo", "Astro",

    "Sigma", "Chad", "Giga", "Skibidi", "Ohio", "Sus", "Amogus", "Based", "Cringe", "Pog",
    "Kek", "Pepe", "Doge", "Cheems", "Walter", "Heisenberg", "Shrek", "Ugandan", "Knuckles",
    "Sonic", "Mario", "Luigi", "Waluigi", "Bowser", "Kirby", "Pikachu",
    "Stonks", "Wojak", "Copium", "Hopium", "Bruh", "Yolo", "Noob", "Pro", "GG", "EZ",
    "Poggers", "Yeet", "Bonk", "Fanum", "Rizz", "Gyatt", "Griddy", "Toilet", "Cameraman",
    "Titan", "Mewing", "Looksmax", "Mog", "Mogged", "Redpilled", "Blackpilled", "Bluepilled",
    "Chud", "Glowie", "Fed", "NPC", "Main", "Side", "Final", "Secret", "Bonus",
    "Troll", "Trolled", "Salty", "Sweaty", "Tryhard", "Sneed", "Chuck", "Gigachad",
    "Grindset", "Hustle", "Bussin", "Sheesh", "Slaps", "Ratio", "L", "W", "Cap", "NoCap",
    "Bet", "Fam", "Bruv", "Peng", "Peak", "Woke", "Chill", "Vibe", "Mood", "Aesthetic",
    "Glow", "Glowup", "Slay", "Queen", "King", "Goddess", "God", "Demon", "Angel", "Devil",
    "Prophet", "Messiah", "Cult", "Cultist", "Sect", "Coven", "Cabal", "Illuminati",
    "Reptilian", "Alien", "UFO",

    "Goku", "Naruto", "Luffy", "Ichigo", "Saitama", "Levi", "Eren", "Mikasa", "Asuka",
    "Rei", "Guts", "Kirito", "Asuna", "Subaru", "Rem", "Ram", "Emilia", "ZeroTwo",
    "Hatsune", "Miku", "Teto", "Nyan", "Kawaii", "Sugoi", "Baka", "Senpai", "Kohai",
    "Waifu", "Husbando", "Weeb", "Otaku", "Normie", "Yandere", "Tsundere", "Kuudere",
    "Deredere", "Gachi", "Konoha", "SoulSociety", "HuecoMundo", "Namek", "PlanetVegeta",
    "DragonBall", "GrandLine", "Wano", "Dressrosa", "Alabasta", "Skypiea", "WaterSeven",
    "EniesLobby", "Marineford", "ImpelDown", "WholeCake", "TottoLand", "Elbaf", "LaughTale",
    "ReverseMountain", "MaryGeoise", "RedLine", "CalmBelt", "FlorianTriangle",
    "ThrillerBark", "Sabaody", "FishmanIsland", "PunkHazard", "Zou", "Egghead", "Hachinosu",
    "GodValley",

    "Boomer", "Zoomer", "Doomer", "Bloomer", "Coomer", "Karen", "Virgin",

    "Area51", "Roswell", "Bermuda", "Atlantis", "ElDorado", "ShangriLa", "Avalon",
    "Camelot", "Narnia", "Hogwarts", "Mordor", "Gondor", "Rohan", "Isengard", "Rivendell",
    "Lothlorien", "Erebor", "Moria", "Numenor", "Valinor", "Westeros", "Essos",
    "Winterfell", "KingsLanding", "Dragonstone", "Braavos", "Meereen", "Astapor",
    "Yunkai", "Volantis", "Pentos", "Myr", "Lys", "Tyrosh", "Qohor", "Norvos", "Lorath",
    "Ib", "Asshai", "YiTi", "Leng", "Carcosa", "Rlyeh", "Innsmouth", "Arkham", "Dunwich",
    "Miskatonic", "Lovecraft", "Cthulhu", "Nyarlathotep", "Azathoth", "Yog", "Shub",
    "Hastur", "Dagon", "Hydra", "Eldritch", "Cosmic", "Astral", "Ethereal", "Celestial",
    "Infernal", "Abyssal", "Chthonic", "Demonic", "Angelic", "Seraphic", "Cherubic", "Arch",
    "Gotham", "Metropolis", "Smallville", "Springfield", "Quahog", "BikiniBottom",
    "SilentHill", "RaccoonCity", "LosSantos", "ViceCity", "LibertyCity",
    "PalletTown", "ViridianCity", "CeruleanCity", "LavenderTown", "SaffronCity",
    "CeladonCity", "FuchsiaCity", "CinnabarIsland"
}

local en_suffixes = {
    "ville", "burg", "ton", "ford", "haven", "port", "city", "grad", "shire", "field",
    "wood", "land", "borough", "chester", "caster", "minster", "mouth", "pool", "stead",
    "wick", "worth", "ham", "by", "thorpe", "ness", "gate", "bridge", "cross", "dale",
    "fell", "holm", "hurst", "ley", "more", "shaw", "stow", "thwaite", "ward", "view",
    "side", "bank", "brook", "burn", "combe", "cote", "croft", "den", "don", "garth",
    "hall", "hay", "head", "hill", "hope", "how", "kirk", "lake", "leigh", "lock", "low",
    "marsh", "mead", "mere", "moor", "mount", "ridge", "scar", "set", "slade", "stall",
    "stan", "stock", "stoke", "stone", "strand", "street", "stroud", "swell", "tide",
    "vale", "wall", "water", "way", "weald", "well", "wharf", "wich", "wide", "will",
    "win", "worthy", "wray", "toft",
    "ohio", "sus", "rizz", "gyatt", "sigma", "chad", "pog", "kek", "bruh", "yeet",
    "bonk", "copium", "hopium", "mald", "seethe", "dilate", "cope", "based", "cringe",
    "stonks", "doge", "cheems", "amogus", "sussy", "baka", "nya", "uwu", "owo", "desu",
    "senpai", "waifu", "husbando", "weeb", "otaku", "noob", "pwn", "gg", "ez", "poggers",
    "chungus", "shrek", "pepe", "wojak", "doomer", "boomer", "zoomer", "coomer", "karen",
    "chud", "glowie", "fed", "npc", "virgin", "gigachad", "skibidi", "toilet", "cameraman",
    "titan", "griddy", "mewing", "looksmax", "mog", "mogged", "redpill", "blackpill",
    "bluepill", "goblin", "gremlin", "slay", "simp", "incel", "normie", "gamer",
    "streamer", "vtuber", "idol", "anime", "manga", "yaoi", "yuri", "oppai", "ecchi",
    "isekai", "shonen", "seinen", "mecha", "kaiju", "sentai", "tokusatsu", "cosplay",
    "con", "fest", "palooza", "stock", "woodstock", "lollapalooza", "coachella",
    "burningman", "comiccon", "animeexpo", "pax", "e3", "blizzcon", "minecon", "roblox",
    "fortnite", "amongus", "fallguys", "gacha", "gachapon", "honkai", "genshin",
    "starrail", "zenless", "arknights", "fgo", "azurlane", "kancolle", "touhou",
    "vocaloid", "utau", "synthv", "cevio", "voiceroid", "miku", "rin", "len", "luka",
    "meiko", "kaito", "gumi", "ia", "yukari", "teto", "neru", "haku", "yowane",
    "akita", "kasane", "kamui", "gakupo"
}

local function generate_random_city_name(language)
    language = language or "en"

    local p, s
    if language == "en" then
        p, s = en_prefixes, en_suffixes
    else
        p, s = prefixes, suffixes
    end

    local use_prefix = math.random() < 0.7
    local prefix = use_prefix and p[math.random(#p)] or ''
    local suffix = s[math.random(#s)]
    local city_name = prefix .. suffix
    return city_name:sub(1, 1):upper() .. city_name:sub(2)
end

return generate_random_city_name