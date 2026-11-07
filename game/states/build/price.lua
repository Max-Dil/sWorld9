-- states/build/price.lua
local type_id = require("states.build.type_id")
local resource_type_id = require("states.resource.type_id")

local exports = {}

exports[type_id.capital] = {
    [1] = {
        [resource_type_id.money] = 0,
        [resource_type_id.wood]  = 0,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 120,
        [resource_type_id.wood]  = 60,
        [resource_type_id.stone] = 45,
        [resource_type_id.iron]  = 35,
        [resource_type_id.gold]  = 45,
    },
    [3] = {
        [resource_type_id.money] = 430,
        [resource_type_id.wood]  = 240,
        [resource_type_id.stone] = 170,
        [resource_type_id.iron]  = 170,
        [resource_type_id.gold]  = 220,
    },
    [4] = {
        [resource_type_id.money] = 1250,
        [resource_type_id.wood]  = 750,
        [resource_type_id.stone] = 650,
        [resource_type_id.iron]  = 650,
        [resource_type_id.gold]  = 600,
    },
    [5] = {
        [resource_type_id.money] = 1950,
        [resource_type_id.wood]  = 1700,
        [resource_type_id.stone] = 1500,
        [resource_type_id.iron]  = 1700,
        [resource_type_id.gold]  = 1600,
    },
    [6] = {
        [resource_type_id.money] = 3250,
        [resource_type_id.wood]  = 2850,
        [resource_type_id.stone] = 2500,
        [resource_type_id.iron]  = 2850,
        [resource_type_id.gold]  = 3600,
    },
}

exports[type_id.logger] = {
    [1] = {
        [resource_type_id.money] = 10,
        [resource_type_id.wood]  = 0,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 20,
        [resource_type_id.wood]  = 20,
        [resource_type_id.stone] = 20,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [3] = {
        [resource_type_id.money] = 80,
        [resource_type_id.wood]  = 40,
        [resource_type_id.stone] = 40,
        [resource_type_id.iron]  = 20,
        [resource_type_id.gold]  = 0,
    },
    [4] = {
        [resource_type_id.money] = 170,
        [resource_type_id.wood]  = 80,
        [resource_type_id.stone] = 130,
        [resource_type_id.iron]  = 170,
        [resource_type_id.gold]  = 40,
    },
}

exports[type_id.quarry] = {
    [1] = {
        [resource_type_id.money] = 20,
        [resource_type_id.wood]  = 20,
        [resource_type_id.stone] = 0,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 40,
        [resource_type_id.wood]  = 40,
        [resource_type_id.stone] = 20,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [3] = {
        [resource_type_id.money] = 80,
        [resource_type_id.wood]  = 80,
        [resource_type_id.stone] = 40,
        [resource_type_id.iron]  = 20,
        [resource_type_id.gold]  = 0,
    },
    [4] = {
        [resource_type_id.money] = 170,
        [resource_type_id.wood]  = 170,
        [resource_type_id.stone] = 80,
        [resource_type_id.iron]  = 80,
        [resource_type_id.gold]  = 20,
    },
}

exports[type_id.metallurgical] = {
    [1] = {
        [resource_type_id.money] = 20,
        [resource_type_id.wood]  = 40,
        [resource_type_id.stone] = 40,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 40,
        [resource_type_id.wood]  = 80,
        [resource_type_id.stone] = 170,
        [resource_type_id.iron]  = 10,
        [resource_type_id.gold]  = 0,
    },
    [3] = {
        [resource_type_id.money] = 80,
        [resource_type_id.wood]  = 170,
        [resource_type_id.stone] = 250,
        [resource_type_id.iron]  = 40,
        [resource_type_id.gold]  = 5,
    },
    [4] = {
        [resource_type_id.money] = 170,
        [resource_type_id.wood]  = 340,
        [resource_type_id.stone] = 290,
        [resource_type_id.iron]  = 80,
        [resource_type_id.gold]  = 100,
    },
}

exports[type_id.gold] = {
    [1] = {
        [resource_type_id.money] = 90,
        [resource_type_id.wood]  = 45,
        [resource_type_id.stone] = 45,
        [resource_type_id.iron]  = 25,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 100,
        [resource_type_id.wood]  = 120,
        [resource_type_id.stone] = 120,
        [resource_type_id.iron]  = 45,
        [resource_type_id.gold]  = 25,
    },
    [3] = {
        [resource_type_id.money] = 210,
        [resource_type_id.wood]  = 240,
        [resource_type_id.stone] = 240,
        [resource_type_id.iron]  = 90,
        [resource_type_id.gold]  = 70,
    },
    [4] = {
        [resource_type_id.money] = 420,
        [resource_type_id.wood]  = 490,
        [resource_type_id.stone] = 490,
        [resource_type_id.iron]  = 180,
        [resource_type_id.gold]  = 140,
    },
}

exports[type_id.bank] = {
    [1] = {
        [resource_type_id.money] = 35,
        [resource_type_id.wood]  = 25,
        [resource_type_id.stone] = 20,
        [resource_type_id.iron]  = 10,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 100,
        [resource_type_id.wood]  = 50,
        [resource_type_id.stone] = 25,
        [resource_type_id.iron]  = 20,
        [resource_type_id.gold]  = 25,
    },
    [3] = {
        [resource_type_id.money] = 210,
        [resource_type_id.wood]  = 100,
        [resource_type_id.stone] = 50,
        [resource_type_id.iron]  = 40,
        [resource_type_id.gold]  = 90,
    },
    [4] = {
        [resource_type_id.money] = 420,
        [resource_type_id.wood]  = 210,
        [resource_type_id.stone] = 160,
        [resource_type_id.iron]  = 80,
        [resource_type_id.gold]  = 210,
    },
}

exports[type_id.warehouse] = {
    [1] = {
        [resource_type_id.money] = 35,
        [resource_type_id.wood]  = 35,
        [resource_type_id.stone] = 20,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 80,
        [resource_type_id.wood]  = 80,
        [resource_type_id.stone] = 40,
        [resource_type_id.iron]  = 10,
        [resource_type_id.gold]  = 0,
    },
    [3] = {
        [resource_type_id.money] = 170,
        [resource_type_id.wood]  = 170,
        [resource_type_id.stone] = 80,
        [resource_type_id.iron]  = 50,
        [resource_type_id.gold]  = 30,
    },
    [4] = {
        [resource_type_id.money] = 340,
        [resource_type_id.wood]  = 340,
        [resource_type_id.stone] = 170,
        [resource_type_id.iron]  = 130,
        [resource_type_id.gold]  = 100,
    },
}

exports[type_id.housing] = {
    [1] = {
        [resource_type_id.money] = 20,
        [resource_type_id.wood]  = 90,
        [resource_type_id.stone] = 20,
        [resource_type_id.iron]  = 0,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 50,
        [resource_type_id.wood]  = 180,
        [resource_type_id.stone] = 90,
        [resource_type_id.iron]  = 20,
        [resource_type_id.gold]  = 0,
    },
    [3] = {
        [resource_type_id.money] = 180,
        [resource_type_id.wood]  = 320,
        [resource_type_id.stone] = 240,
        [resource_type_id.iron]  = 50,
        [resource_type_id.gold]  = 35,
    },
    [4] = {
        [resource_type_id.money] = 350,
        [resource_type_id.wood]  = 550,
        [resource_type_id.stone] = 420,
        [resource_type_id.iron]  = 100,
        [resource_type_id.gold]  = 100,
    },
}

exports[type_id.fortress] = {
    [1] = {
        [resource_type_id.money] = 70,
        [resource_type_id.wood]  = 35,
        [resource_type_id.stone] = 70,
        [resource_type_id.iron]  = 5,
        [resource_type_id.gold]  = 0,
    },
    [2] = {
        [resource_type_id.money] = 140,
        [resource_type_id.wood]  = 70,
        [resource_type_id.stone] = 140,
        [resource_type_id.iron]  = 35,
        [resource_type_id.gold]  = 20,
    },
    [3] = {
        [resource_type_id.money] = 280,
        [resource_type_id.wood]  = 140,
        [resource_type_id.stone] = 250,
        [resource_type_id.iron]  = 70,
        [resource_type_id.gold]  = 50,
    },
    [4] = {
        [resource_type_id.money] = 550,
        [resource_type_id.wood]  = 280,
        [resource_type_id.stone] = 350,
        [resource_type_id.iron]  = 250,
        [resource_type_id.gold]  = 140,
    },
}

exports[type_id.barracks] = {
    [1] = {
        [resource_type_id.money] = 35,
        [resource_type_id.wood]  = 70,
        [resource_type_id.stone] = 35,
        [resource_type_id.iron]  = 35,
        [resource_type_id.gold]  = 5,
    },
    [2] = {
        [resource_type_id.money] = 70,
        [resource_type_id.wood]  = 130,
        [resource_type_id.stone] = 70,
        [resource_type_id.iron]  = 70,
        [resource_type_id.gold]  = 20,
    },
    [3] = {
        [resource_type_id.money] = 130,
        [resource_type_id.wood] = 200,
        [resource_type_id.stone] = 130,
        [resource_type_id.iron] = 130,
        [resource_type_id.gold] = 40,
    },
    [4] = {
        [resource_type_id.money] = 270,
        [resource_type_id.wood] = 340,
        [resource_type_id.stone] = 270,
        [resource_type_id.iron] = 270,
        [resource_type_id.gold] = 130,
    },
}

exports[type_id.tank] = {
    [1] = {
        [resource_type_id.money] = 140,
        [resource_type_id.wood]  = 70,
        [resource_type_id.stone] = 60,
        [resource_type_id.iron]  = 140,
        [resource_type_id.gold]  = 35,
    },
    [2] = {
        [resource_type_id.money] = 280,
        [resource_type_id.wood]  = 140,
        [resource_type_id.stone] = 110,
        [resource_type_id.iron]  = 140,
        [resource_type_id.gold] = 60,
    },
    [3] = {
        [resource_type_id.money] = 550,
        [resource_type_id.wood]  = 280,
        [resource_type_id.stone] = 220,
        [resource_type_id.iron]  = 280,
        [resource_type_id.gold]  = 80,
    },
    [4] = {
        [resource_type_id.money] = 1100,
        [resource_type_id.wood]  = 550,
        [resource_type_id.stone] = 450,
        [resource_type_id.iron]  = 550,
        [resource_type_id.gold]  = 170,
    },
}

exports[type_id.gunner] = {
    [1] = {
        [resource_type_id.money] = 280,
        [resource_type_id.wood]  = 140,
        [resource_type_id.stone] = 110,
        [resource_type_id.iron]  = 280,
        [resource_type_id.gold]  = 140,
    },
    [2] = {
        [resource_type_id.money] = 550,
        [resource_type_id.wood]  = 280,
        [resource_type_id.stone] = 220,
        [resource_type_id.iron]  = 280,
        [resource_type_id.gold]  = 280,
    },
    [3] = {
        [resource_type_id.money] = 1100,
        [resource_type_id.wood]  = 550,
        [resource_type_id.stone] = 450,
        [resource_type_id.iron]  = 550,
        [resource_type_id.gold]  = 550,
    },
    [4] = {
        [resource_type_id.money] = 2250,
        [resource_type_id.wood]  = 1100,
        [resource_type_id.stone] = 900,
        [resource_type_id.iron]  = 1100,
        [resource_type_id.gold]  = 1100,
    },
}

return exports