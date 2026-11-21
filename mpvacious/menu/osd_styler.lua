--[[
Copyright: Ajatt-Tools and contributors; https://github.com/Ajatt-Tools
License: GNU GPL, version 3 or later; http://www.gnu.org/licenses/gpl.html

A helper class for styling OSD messages
http://docs.aegisub.org/3.2/ASS_Tags/
]]

local h = require("helpers")
local OSD = {
    messages = {},
    border_size = 2.5,
    font_size = 30,
    font_name = "Noto Sans CJK JP",
}

function OSD:new(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self
    o.messages = {}
    return o
end

function OSD:append(s)
    table.insert(self.messages, tostring(s))
    return self
end

function OSD:start_line()
    return self:new_layer():border(self.border_size):fsize(self.font_size):font(self.font_name)
end

function OSD:newline()
    return self:append([[\N]])
end

function OSD:tab()
    return self:append([[\h\h\h\h]])
end

--- Set a numeric font size and append its ASS tag.
function OSD:fsize(size)
    h.assert_type(size, "number")
    self.font_size = size
    return self:append("{\\fs"):append(size):append("}")
end

--- Set a nonempty font name and append its ASS tag.
function OSD:font(name)
    h.assert_type(name, "string")
    if h.is_empty(name) then
        error("invalid name")
    end
    self.font_name = name
    return self:append("{\\fn"):append(name):append("}")
end

--- Set a numeric border width and append its ASS tag.
function OSD:border(size)
    h.assert_type(size, "number")
    self.border_size = size
    return self:append(string.format("{\\bord%.3f}", size))
end

--- Append a position after validating both numeric coordinates.
function OSD:pos(x, y)
    h.assert_type(x, "number")
    h.assert_type(y, "number")
    return self:append(string.format("{\\pos(%d,%d)}", x, y))
end

--- Append one of ASS's nine numeric alignment positions and return this builder.
function OSD:align(number)
    h.assert_in(number, { 1, 2, 3, 4, 5, 6, 7, 8, 9 })
    return self:append("{\\an"):append(number):append("}")
end

function OSD:get_text()
    return table.concat(self.messages)
end

--- Append a text-color tag from a string containing an RGB hexadecimal code.
function OSD:color(code)
    h.assert_type(code, "string")
    return self:append("{\\1c&H"):append(code:sub(5, 6)):append(code:sub(3, 4)):append(code:sub(1, 2)):append("&}")
end

function OSD:text(text)
    return self:append(text)
end

--- Display a negative boundary with its sign so it doesn't look like an unset boundary.
function OSD:timing(seconds)
    if seconds ~= nil and seconds < 0 then
        return self:text("-" .. h.human_readable_time(-seconds))
    end
    return self:text(h.human_readable_time(seconds))
end

function OSD:new_layer()
    return self:append("\n")
end

function OSD:bold(s)
    return self:append("{\\b1}"):append(s):append("{\\b0}")
end

function OSD:italics(s)
    return self:append("{\\i1}"):append(s):append("{\\i0}")
end

function OSD:submenu(text)
    return self:color("ffe1d0"):bold(text):color("ffffff")
end

function OSD:item(text)
    return self:color("fef6dd"):bold(text):color("ffffff")
end

function OSD:green(text)
    return self:color("48a868"):bold(text):color("ffffff")
end

function OSD:red(text)
    return self:color("ff0000"):bold(text):color("ffffff")
end

function OSD:blue(text)
    return self:color("0693e3"):bold(text):color("ffffff")
end

return OSD
