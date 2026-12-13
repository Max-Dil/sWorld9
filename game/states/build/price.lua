-- states/build/price.lua
local type_id = require("states.build.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.capital] = {
    [1] = {
        [resource_type_id.money] = 0,
        [resource_type_id.wood] = 0,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 2500,
        [resource_type_id.wood] = 1200,
        [resource_type_id.stone] = 1000,
        [resource_type_id.iron] = 750,
        [resource_type_id.gold] = 1000,
    },
    [3] = {
        [resource_type_id.money] = 10000,
        [resource_type_id.wood] = 5600,
        [resource_type_id.stone] = 4000,
        [resource_type_id.iron] = 4000,
        [resource_type_id.gold] = 5000,
    },
    [4] = {
        [resource_type_id.money] = 30000,
        [resource_type_id.wood] = 18000,
        [resource_type_id.stone] = 16000,
        [resource_type_id.iron] = 16000,
        [resource_type_id.gold] = 15000,
    },
    [5] = {
        [resource_type_id.money] = 90000,
        [resource_type_id.wood] = 80000,
        [resource_type_id.stone] = 70000,
        [resource_type_id.iron] = 80000,
        [resource_type_id.gold] = 75000,
    },
}

exports[type_id.logger] = {
    [1] = {
        [resource_type_id.money] = 30,
        [resource_type_id.wood] = 0,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 60,
        [resource_type_id.wood] = 50,
        [resource_type_id.stone] = 60,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [3] = {
        [resource_type_id.money] = 240,
        [resource_type_id.wood] = 120,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron] = 60,
        [resource_type_id.gold] = 0,
    },
    [4] = {
        [resource_type_id.money] = 480,
        [resource_type_id.wood] = 240,
        [resource_type_id.stone] = 360,
        [resource_type_id.iron] = 480,
        [resource_type_id.gold] = 120,
    },
}

exports[type_id.quarry] = {
    [1] = {
        [resource_type_id.money] = 60,
        [resource_type_id.wood] = 60,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 120,
        [resource_type_id.wood] = 120,
        [resource_type_id.stone] = 60,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [3] = {
        [resource_type_id.money] = 240,
        [resource_type_id.wood] = 240,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron] = 60,
        [resource_type_id.gold] = 0,
    },
    [4] = {
        [resource_type_id.money] = 480,
        [resource_type_id.wood] = 480,
        [resource_type_id.stone] = 240,
        [resource_type_id.iron] = 240,
        [resource_type_id.gold] = 60,
    },
}

exports[type_id.metallurgical] = {
    [1] = {
        [resource_type_id.money] = 60,
        [resource_type_id.wood] = 120,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 120,
        [resource_type_id.wood] = 240,
        [resource_type_id.stone] = 480,
        [resource_type_id.iron] = 30,
        [resource_type_id.gold] = 0,
    },
    [3] = {
        [resource_type_id.money] = 240,
        [resource_type_id.wood] = 480,
        [resource_type_id.stone] = 720,
        [resource_type_id.iron] = 120,
        [resource_type_id.gold] = 20,
    },
    [4] = {
        [resource_type_id.money] = 480,
        [resource_type_id.wood] = 960,
        [resource_type_id.stone] = 840,
        [resource_type_id.iron] = 240,
        [resource_type_id.gold] = 300,
    },
}

exports[type_id.gold] = {
    [1] = {
        [resource_type_id.money] = 250,
        [resource_type_id.wood] = 125,
        [resource_type_id.stone] = 125,
        [resource_type_id.iron] = 75,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 300,
        [resource_type_id.wood] = 350,
        [resource_type_id.stone] = 350,
        [resource_type_id.iron] = 125,
        [resource_type_id.gold] = 75,
    },
    [3] = {
        [resource_type_id.money] = 600,
        [resource_type_id.wood] = 700,
        [resource_type_id.stone] = 700,
        [resource_type_id.iron] = 250,
        [resource_type_id.gold] = 200,
    },
    [4] = {
        [resource_type_id.money] = 1200,
        [resource_type_id.wood] = 1400,
        [resource_type_id.stone] = 1400,
        [resource_type_id.iron] = 500,
        [resource_type_id.gold] = 400,
    },
}

exports[type_id.bank] = {
    [1] = {
        [resource_type_id.money] = 100,
        [resource_type_id.wood] = 75,
        [resource_type_id.stone] = 60,
        [resource_type_id.iron] = 30,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 300,
        [resource_type_id.wood] = 150,
        [resource_type_id.stone] = 75,
        [resource_type_id.iron] = 60,
        [resource_type_id.gold] = 75,
    },
    [3] = {
        [resource_type_id.money] = 600,
        [resource_type_id.wood] = 300,
        [resource_type_id.stone] = 150,
        [resource_type_id.iron] = 120,
        [resource_type_id.gold] = 250,
    },
    [4] = {
        [resource_type_id.money] = 1200,
        [resource_type_id.wood] = 600,
        [resource_type_id.stone] = 450,
        [resource_type_id.iron] = 240,
        [resource_type_id.gold] = 600,
    },
}

exports[type_id.warehouse] = {
    [1] = {
        [resource_type_id.money] = 100,
        [resource_type_id.wood] = 100,
        [resource_type_id.stone] = 60,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 240,
        [resource_type_id.wood] = 240,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron] = 30,
        [resource_type_id.gold] = 0,
    },
    [3] = {
        [resource_type_id.money] = 480,
        [resource_type_id.wood] = 480,
        [resource_type_id.stone] = 240,
        [resource_type_id.iron] = 140,
        [resource_type_id.gold] = 90,
    },
    [4] = {
        [resource_type_id.money] = 960,
        [resource_type_id.wood] = 960,
        [resource_type_id.stone] = 480,
        [resource_type_id.iron] = 360,
        [resource_type_id.gold] = 300,
    },
}

exports[type_id.housing] = {
    [1] = {
        [resource_type_id.money] = 50,
        [resource_type_id.wood] = 250,
        [resource_type_id.stone] = 50,
        [resource_type_id.iron] = 0,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 150,
        [resource_type_id.wood] = 500,
        [resource_type_id.stone] = 250,
        [resource_type_id.iron] = 50,
        [resource_type_id.gold] = 0,
    },
    [3] = {
        [resource_type_id.money] = 500,
        [resource_type_id.wood] = 900,
        [resource_type_id.stone] = 700,
        [resource_type_id.iron] = 150,
        [resource_type_id.gold] = 100,
    },
    [4] = {
        [resource_type_id.money] = 1000,
        [resource_type_id.wood] = 1600,
        [resource_type_id.stone] = 1200,
        [resource_type_id.iron] = 300,
        [resource_type_id.gold] = 300,
    },
}

exports[type_id.fortress] = {
    [1] = {
        [resource_type_id.money] = 250,
        [resource_type_id.wood] = 125,
        [resource_type_id.stone] = 250,
        [resource_type_id.iron] = 25,
        [resource_type_id.gold] = 0,
    },
    [2] = {
        [resource_type_id.money] = 500,
        [resource_type_id.wood] = 250,
        [resource_type_id.stone] = 500,
        [resource_type_id.iron] = 125,
        [resource_type_id.gold] = 75,
    },
    [3] = {
        [resource_type_id.money] = 1000,
        [resource_type_id.wood] = 500,
        [resource_type_id.stone] = 875,
        [resource_type_id.iron] = 250,
        [resource_type_id.gold] = 175,
    },
    [4] = {
        [resource_type_id.money] = 2000,
        [resource_type_id.wood] = 1000,
        [resource_type_id.stone] = 1250,
        [resource_type_id.iron] = 875,
        [resource_type_id.gold] = 500,
    },
}

exports[type_id.barracks] = {
    [1] = {
        [resource_type_id.money] = 120,
        [resource_type_id.wood] = 240,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron] = 120,
        [resource_type_id.gold] = 20,
    },
    [2] = {
        [resource_type_id.money] = 240,
        [resource_type_id.wood] = 480,
        [resource_type_id.stone] = 240,
        [resource_type_id.iron] = 240,
        [resource_type_id.gold] = 75,
    },
    [3] = {
        [resource_type_id.money] = 480,
        [resource_type_id.wood] = 720,
        [resource_type_id.stone] = 480,
        [resource_type_id.iron] = 480,
        [resource_type_id.gold] = 150,
    },
    [4] = {
        [resource_type_id.money] = 960,
        [resource_type_id.wood] = 1200,
        [resource_type_id.stone] = 960,
        [resource_type_id.iron] = 960,
        [resource_type_id.gold] = 480,
    },
}

exports[type_id.tank] = {
    [1] = {
        [resource_type_id.money] = 500,
        [resource_type_id.wood] = 250,
        [resource_type_id.stone] = 200,
        [resource_type_id.iron] = 500,
        [resource_type_id.gold] = 125,
    },
    [2] = {
        [resource_type_id.money] = 1000,
        [resource_type_id.wood] = 500,
        [resource_type_id.stone] = 400,
        [resource_type_id.iron] = 500,
        [resource_type_id.gold] = 200,
    },
    [3] = {
        [resource_type_id.money] = 2000,
        [resource_type_id.wood] = 1000,
        [resource_type_id.stone] = 800,
        [resource_type_id.iron] = 1000,
        [resource_type_id.gold] = 300,
    },
    [4] = {
        [resource_type_id.money] = 4000,
        [resource_type_id.wood] = 2000,
        [resource_type_id.stone] = 1600,
        [resource_type_id.iron] = 2000,
        [resource_type_id.gold] = 600,
    },
}

exports[type_id.gunner] = {
    [1] = {
        [resource_type_id.money] = 1000,
        [resource_type_id.wood] = 500,
        [resource_type_id.stone] = 400,
        [resource_type_id.iron] = 1000,
        [resource_type_id.gold] = 500,
    },
    [2] = {
        [resource_type_id.money] = 2000,
        [resource_type_id.wood] = 1000,
        [resource_type_id.stone] = 800,
        [resource_type_id.iron] = 1000,
        [resource_type_id.gold] = 1000,
    },
    [3] = {
        [resource_type_id.money] = 4000,
        [resource_type_id.wood] = 2000,
        [resource_type_id.stone] = 1600,
        [resource_type_id.iron] = 2000,
        [resource_type_id.gold] = 2000,
    },
    [4] = {
        [resource_type_id.money] = 8000,
        [resource_type_id.wood] = 4000,
        [resource_type_id.stone] = 3200,
        [resource_type_id.iron] = 4000,
        [resource_type_id.gold] = 4000,
    },
}

return exports