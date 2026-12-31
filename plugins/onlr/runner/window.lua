-- Hides LÖVE's window on Windows, for a runner that nobody sees (DESIGN 12.1): SDL's offscreen driver cannot start LÖVE there, so LÖVE opens
-- its window, and this hides it at once. Elsewhere there is no window.

return function()
  if love.system.getOS() ~= "Windows" then
    return
  end
  local ok, ffi = pcall(require, "ffi")
  if not ok then
    return
  end
  pcall(function()
    ffi.cdef([[
      typedef struct SDL_Window SDL_Window;
      SDL_Window *SDL_GL_GetCurrentWindow(void);
      void SDL_HideWindow(SDL_Window *window);
    ]])
    local sdl = ffi.load("SDL2")
    local window = sdl.SDL_GL_GetCurrentWindow()
    if window ~= nil then
      sdl.SDL_HideWindow(window)
    end
  end)
end
