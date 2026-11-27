-- Convert HTML tables emitted by PDF OCR or Pandoc back to native tables.
local function html_block(block)
  if block.format == "html" and block.text:lower():match("^%s*<table[%s>]") then
    return pandoc.read(block.text, "html+tex_math_dollars").blocks
  end
end

-- The process runs in the Markdown source directory.
local function local_image(image)
  local source = image.src
  if source:sub(1, 5) == "data:" then
    return
  end
  if source:match("^[%a][%w+%.%-]*:") or source:sub(1, 2) == "//" then
    error("离线转换无法读取外部图片 " .. source, 0)
  end
  local path = source:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  local file = io.open(path, "rb")
  if not file then
    error("找不到或无法读取图片 " .. source, 0)
  end
  file:close()
end

return { { RawBlock = html_block }, { Image = local_image } }
