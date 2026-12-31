// SPDX-License-Identifier: GPL-3.0-or-later
// Converters: what is typed, and one unit in another
.pragma library
.import "engine.js" as Engine

const Dec = Engine.Dec;

// [name, how many of the first unit]. Temperature has its own rule
const UNITS = {
    "volume-unit": [["Milliliters", "0.001"], ["Cubic centimeters", "0.001"], ["Liters", "1"], ["Cubic meters", "1000"], ["Teaspoons (US)", "0.00492892159375"], ["Tablespoons (US)", "0.01478676478125"], ["Fluid ounces (US)", "0.0295735295625"], ["Cups (US)", "0.2365882365"], ["Pints (US)", "0.473176473"], ["Quarts (US)", "0.946352946"], ["Gallons (US)", "3.785411784"], ["Cubic inches", "0.016387064"], ["Cubic feet", "28.316846592"], ["Cubic yards", "764.554857984"], ["Fluid ounces (UK)", "0.0284130625"], ["Pints (UK)", "0.56826125"], ["Quarts (UK)", "1.1365225"], ["Gallons (UK)", "4.54609"]],
    "length": [["Nanometers", "1e-9"], ["Microns", "1e-6"], ["Millimeters", "0.001"], ["Centimeters", "0.01"], ["Meters", "1"], ["Kilometers", "1000"], ["Inches", "0.0254"], ["Feet", "0.3048"], ["Yards", "0.9144"], ["Miles", "1609.344"], ["Nautical miles", "1852"]],
    "weight": [["Carats", "0.0002"], ["Milligrams", "1e-6"], ["Centigrams", "1e-5"], ["Decigrams", "0.0001"], ["Grams", "0.001"], ["Dekagrams", "0.01"], ["Hectograms", "0.1"], ["Kilograms", "1"], ["Metric tonnes", "1000"], ["Ounces", "0.028349523125"], ["Pounds", "0.45359237"], ["Stone", "6.35029318"], ["Short tons (US)", "907.18474"], ["Long tons (UK)", "1016.0469088"]],
    "temperature": [["Celsius", ""], ["Fahrenheit", ""], ["Kelvin", ""]],
    "energy": [["Electron volts", "1.602176634e-19"], ["Joules", "1"], ["Kilojoules", "1000"], ["Thermal calories", "4.184"], ["Food calories", "4184"], ["Foot-pounds", "1.3558179483314004"], ["British thermal units", "1055.05585262"], ["Kilowatt-hours", "3600000"]],
    "area": [["Square millimeters", "1e-6"], ["Square centimeters", "0.0001"], ["Square meters", "1"], ["Hectares", "10000"], ["Square kilometers", "1000000"], ["Square inches", "0.00064516"], ["Square feet", "0.09290304"], ["Square yards", "0.83612736"], ["Acres", "4046.8564224"], ["Square miles", "2589988.110336"]],
    "speed": [["Centimeters per second", "0.01"], ["Meters per second", "1"], ["Kilometers per hour", "0.27777777777777777777777777777777777778"], ["Feet per second", "0.3048"], ["Miles per hour", "0.44704"], ["Knots", "0.51444444444444444444444444444444444444"], ["Mach", "340.3"]],
    "time": [["Microseconds", "1e-6"], ["Milliseconds", "0.001"], ["Seconds", "1"], ["Minutes", "60"], ["Hours", "3600"], ["Days", "86400"], ["Weeks", "604800"], ["Years", "31557600"]],
    "power": [["Watts", "1"], ["Kilowatts", "1000"], ["Horsepower (US)", "745.69987158227022"], ["Foot-pounds/minute", "0.0225969658055233"], ["BTUs/minute", "17.584264210333333"]],
    "data": [["Bits", "0.125"], ["Bytes", "1"], ["Kilobits", "125"], ["Kibibits", "128"], ["Kilobytes", "1000"], ["Kibibytes", "1024"], ["Megabits", "125000"], ["Mebibits", "131072"], ["Megabytes", "1e6"], ["Mebibytes", "1048576"], ["Gigabits", "1.25e8"], ["Gibibits", "134217728"], ["Gigabytes", "1e9"], ["Gibibytes", "1073741824"], ["Terabytes", "1e12"], ["Tebibytes", "1099511627776"], ["Petabytes", "1e15"], ["Pebibytes", "1125899906842624"]],
    "pressure": [["Atmospheres", "101325"], ["Bars", "100000"], ["Kilopascals", "1000"], ["Millimeters of mercury", "133.322387415"], ["Pascals", "1"], ["Pounds per square inch", "6894.757293168361"]],
    "angle": [["Degrees", "1"], ["Radians", "57.295779513082320876798154814105170332"], ["Gradians", "0.9"]]
};

function convert(kind, from, to, text, units) {
    const v = new Dec(text.replace(/[.]$/, "") || "0");
    if (kind === "temperature") {
        const c = from === 0 ? v : from === 1 ? v.minus(32).times(5).div(9) : v.minus("273.15");
        return to === 0 ? c : to === 1 ? c.times(9).div(5).plus(32) : c.plus("273.15");
    }
    // Rates say how many for one euro, the other units how many of the first
    if (units)
        return v.times(units[to][1]).div(units[from][1]);
    return v.times(UNITS[kind][from][1]).div(UNITS[kind][to][1]);
}

function convertText(kind, from, to, text, units) {
    const r = convert(kind, from, to, text, units);
    if (units)      // money: cents, and more places only for less than one
        return r.isZero() ? "0" : r.abs().gte(1) ? r.toFixed(2) : r.toSignificantDigits(4).toFixed();
    const v = r.toSignificantDigits(from === to ? 15 : 7);
    return v.abs().gte("1e15") || !v.isZero() && v.abs().lt("1e-9") ? v.toExponential() : v.toFixed();
}

const FIRST_PAIR = { "volume-unit": [4, 0], "length": [6, 3], "weight": [7, 10], "energy": [4, 2], "area": [6, 2], "speed": [2, 4], "time": [4, 3], "power": [1, 2], "data": [12, 13] };

function typed(before, key) {
    if (key === "CE" || key === "clear")
        return "0";
    if (key === "back")
        return before.length > 1 && !/^-.$/.test(before) ? before.slice(0, -1) : "0";
    if (key === "±")
        return before[0] === "-" ? before.slice(1) : before === "0" ? before : `-${before}`;
    if (key === ".")
        return before.includes(".") ? before : `${before}.`;
    return before.replace(/[-.]/g, "").length >= 15 ? before : before === "0" ? key : before + key;
}
