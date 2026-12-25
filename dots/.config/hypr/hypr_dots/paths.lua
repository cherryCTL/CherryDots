local function normalize_absolute_path(path)
    if type(path) ~= "string" or path == "" or path:sub(1, 1) ~= "/" then
        return nil
    end
    local normalized = path:gsub("/+$", "")
    return normalized ~= "" and normalized or "/"
end

local config_home = normalize_absolute_path(os.getenv("XDG_CONFIG_HOME"))
if not config_home then
    local home = normalize_absolute_path(os.getenv("HOME"))
    if not home then
        error("HOME is not an absolute path; cannot resolve Hyprland configuration paths")
    end
    config_home = (home == "/" and "" or home) .. "/.config"
end

-- Join from an empty prefix when config_home is the filesystem root.
-- This avoids doubled leading separators for XDG_CONFIG_HOME=/.
local config_prefix = config_home == "/" and "" or config_home
local hypr = config_prefix .. "/hypr"
local dots = hypr .. "/hypr_dots"

return {
    config_home = config_home,
    hypr = hypr,
    dots = dots,
    profiles = dots .. "/profiles",
    custom_profiles = dots .. "/profiles/custom",
}
