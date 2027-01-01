-- The window of a runner that nobody sees (DESIGN 12.1, 12.10), which LÖVE needs to draw at all: on Linux SDL's offscreen driver makes one that is
-- no screen's, and on Windows, where that driver cannot start LÖVE, LÖVE's own window is hidden.

local window = {}

local ffi, sdl, egl
local own -- the picture that the window was given in place of SDL's, which is free again once the window has another
local CONFIG_ID, NONE, HEIGHT, WIDTH, DRAW = 0x3028, 0x3038, 0x3056, 0x3057, 0x3059

-- SDL's functions, which LÖVE has loaded; nil when LuaJIT's FFI cannot be used.
local function load()
  if sdl ~= nil then
    return sdl
  end
  sdl = false
  local ok
  ok, ffi = pcall(require, "ffi")
  if not ok then
    return sdl
  end
  pcall(function()
    -- under names of ONLR's own, so a game may declare SDL's and EGL's itself
    ffi.cdef([[
      typedef struct { uint32_t type, timestamp, windowID; uint8_t event, padding[3]; int32_t data1, data2; uint8_t rest[64]; } onlrWindowEvent;
      void *onlrCurrentWindow(void) __asm__("SDL_GL_GetCurrentWindow");
      void onlrHideWindow(void *window) __asm__("SDL_HideWindow");
      void onlrSetWindowSize(void *window, int width, int height) __asm__("SDL_SetWindowSize");
      uint32_t onlrWindowID(void *window) __asm__("SDL_GetWindowID");
      int onlrPushEvent(void *event) __asm__("SDL_PushEvent");
      void *onlrDisplay(void) __asm__("eglGetCurrentDisplay");
      void *onlrContext(void) __asm__("eglGetCurrentContext");
      void *onlrSurface(int which) __asm__("eglGetCurrentSurface");
      int onlrQuerySurface(void *display, void *surface, int attribute, int *value) __asm__("eglQuerySurface");
      int onlrQueryContext(void *display, void *context, int attribute, int *value) __asm__("eglQueryContext");
      int onlrChooseConfig(void *display, const int *attributes, void **configs, int size, int *count) __asm__("eglChooseConfig");
      void *onlrMakeSurface(void *display, void *config, const int *attributes) __asm__("eglCreatePbufferSurface");
      int onlrMakeCurrent(void *display, void *draw, void *read, void *context) __asm__("eglMakeCurrent");
      int onlrFreeSurface(void *display, void *surface) __asm__("eglDestroySurface");
    ]])
    sdl = ffi.os == "Windows" and ffi.load("SDL2") or ffi.C
    egl = ffi.os ~= "Windows" and ffi.load("libEGL.so.1") or nil
  end)
  return sdl
end

---Hides the window on Windows; elsewhere nobody sees one.
function window.hide()
  if love.system.getOS() ~= "Windows" or not load() then
    return
  end
  pcall(function()
    local shown = sdl.onlrCurrentWindow()
    if shown ~= nil then
      sdl.onlrHideWindow(shown)
    end
  end)
end

-- Gives the offscreen window a picture of at least a size: SDL's own keeps the size that the window had when LÖVE made it. The new one takes its
-- place under LÖVE, which keeps its images, canvases and shaders, as they belong to the same context.
local function growPicture(width, height)
  local display, context, current = egl.onlrDisplay(), egl.onlrContext(), egl.onlrSurface(DRAW)
  local value, count, config = ffi.new("int[1]"), ffi.new("int[1]"), ffi.new("void *[1]")
  egl.onlrQuerySurface(display, current, WIDTH, value)
  local w = value[0]
  egl.onlrQuerySurface(display, current, HEIGHT, value)
  local h = value[0]
  if w >= width and h >= height then
    return
  end
  egl.onlrQueryContext(display, context, CONFIG_ID, value)
  assert(egl.onlrChooseConfig(display, ffi.new("int[3]", { CONFIG_ID, value[0], NONE }), config, 1, count) ~= 0 and count[0] == 1)
  -- with room, so a divider that is dragged does not make one at each step
  local size = ffi.new("int[5]", { WIDTH, math.max(w, math.ceil(width * 1.25)), HEIGHT, math.max(h, math.ceil(height * 1.25)), NONE })
  local made = egl.onlrMakeSurface(display, config[0], size)
  assert(made ~= nil and egl.onlrMakeCurrent(display, made, made, context) ~= 0)
  if own then
    egl.onlrFreeSurface(display, own)
  end
  own = made
end

---Gives the window another size, as a user who drags its edge: the game gets LÖVE's resize, and keeps what it drew into its canvases, which
---love.window.setMode would lose. Where that fails, setMode gives the size.
---@param width integer
---@param height integer
function window.resize(width, height)
  local done = load() and pcall(function()
    local shown = sdl.onlrCurrentWindow()
    assert(shown ~= nil)
    if egl then
      growPicture(width, height)
    end
    sdl.onlrSetWindowSize(shown, width, height)
    if egl then
      -- SDL tells LÖVE only of a size that the user gave the window, so this says so; on Windows the system does
      local event = ffi.new("onlrWindowEvent")
      event.type, event.windowID, event.event, event.data1, event.data2 = 0x200, sdl.onlrWindowID(shown), 5, width, height
      sdl.onlrPushEvent(event)
    end
  end)
  if not done then
    love.window.updateMode(width, height, {})
  end
end

return window
