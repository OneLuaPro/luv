-- A thread may be started in a coroutine that is collected before the event
-- loop has cleaned up the thread. luv must not use the state of this coroutine
-- any more. The code runs in a process of its own, because the error is a
-- crash.
local code = [[
  local uv = require('luv')
  for _ = 1, 20 do
    coroutine.wrap(function ()
      uv.new_thread(function () end):join()
    end)()
  end
  -- Collect the coroutines and overwrite their memory.
  collectgarbage()
  collectgarbage()
  local filler = {}
  for size = 100, 400 do
    for i = 1, 100 do
      filler[#filler + 1] = string.rep('\255', size) .. i
    end
  end
  uv.run()
  os.exit(7)
]]

return require('lib/tap')(function (test)

  test("thread started in a collected coroutine", function (_, _, _, uv)
    local handle, exit_code, exit_signal
    handle = assert(uv.spawn(uv.exepath(), {
      args = {"-e", "package.cpath = [[" .. package.cpath .. "]] " .. code},
      stdio = {nil, 1, 2},
    }, function (status, signal)
      exit_code, exit_signal = status, signal
      uv.close(handle)
    end))
    uv.run()
    assert(exit_code == 7 and exit_signal == 0,
      "exit code " .. tostring(exit_code) .. ", signal " .. tostring(exit_signal))
  end)

end)
