local config = require("config")
local mapping = require("mapping")

local function getData(endpoint)
    local response = http.get(config.gotrainURL .. endpoint)
    if not response then
        return nil
    end
    local data = response.readAll()
    response.close()
    return textutils.unserializeJSON(data)
end

local function getTemplate(name)
    local file = fs.open("templates/" .. name .. ".html", "r")
    if not file then
        return nil
    end
    local template = file.readAll()
    file.close()
    return template
end

local function fillTemplate(template, data)
    for key, value in pairs(data) do
        if type(value) == "string" then
            print(value)
            template = string.gsub(template, "{" .. key .. "}", value)
        end
    end
    return template
end

local function generateDeparturesElement(data)
    local elements = {}
    for i,o in pairs(data.departures) do
        local element = getTemplate("elements/departure")
        element = fillTemplate(element, o)
        table.insert(elements, element)
    end
    return table.concat(elements, "\n")
end

local function process(req,res)
    local url = req.getURL()
    local parts = {}
    for part in string.gmatch(url, "[^/]+") do
        table.insert(parts, part)
    end
    if not parts[1] then
        res.write(fillTemplate(getTemplate("index"), getData("/v2/departures/stats")))
    end
    if parts[1] == "list" then
        res.write(fillTemplate(getTemplate("list"), {}))
    else
        local stationData = getData("/v2/departures/station/" .. parts[1])
        for i,o in pairs(stationData.departures) do
            local function isDST(timestamp)
                local date = os.date("*t", timestamp)
                local march = os.time({year=date.year, month=3, day=1})
                local november = os.time({year=date.year, month=11, day=1})
                local marchSunday = march + ((8 - os.date("*t", march).wday) % 7) * 86400
                local novemberSunday = november + ((2 - os.date("*t", november).wday) % 7) * 86400
                return timestamp >= marchSunday and timestamp < novemberSunday
            end

            


            local pattern = "(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)Z"
            local year, month, day, hour, min, sec = string.match(o.departure_time, pattern)
            local timestamp = os.time({year=year, month=month, day=day, hour=hour, min=min, sec=sec})
            if isDST(timestamp) then
                timestamp = timestamp + 3600
            end
            local delayString = ""
            if math.floor((o.delay + 30 ) / 60) == 0 then
                delayString = " (+" .. math.floor(o.delay / 60) .. "m)"
            end
            stationData.departures[i].departure_time_formatted = os.date("%H:%M", timestamp)
            if not o.via then
                stationData.departures[i].via = ""
            end
        end

        stationData.station_name = mapping.code_to_name[parts[1]] or parts[1]
        stationData.departures_element = generateDeparturesElement(stationData)
        res.write(fillTemplate(getTemplate("station"), stationData))
    end

    res.setResponseHeader("Content-Type", "text/html")
    res.close()
end

http.listen(config.port,process)