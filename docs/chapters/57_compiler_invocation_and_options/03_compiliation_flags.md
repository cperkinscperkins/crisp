# Compiliation Flags ✅


#### `-D` 📝

Used to define parameter values ( see `def-parameter`)
Example: `crisp.exe -DSTART_INDEX=20` 

#### Math Flags `--math-precision` ✅

The `--math-precision` flag can be set to `fast`or `ieee`. But note that Crisp supports
in-file precision election. See the section on [Math Precision](#precision) above. Defaults to `ieee`

Also, there is a `--force-math-precision` flag that can override, but its use is discouraged.
It is intended for testing and validation and shouldn't be used generally.

#### --denormal-handling=ftz|preserve ✅
Only relevant for IEEE precision (not `fast`). Defaults to `preserve`.



