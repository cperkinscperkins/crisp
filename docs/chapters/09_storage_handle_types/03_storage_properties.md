# Storage Properties ✅


 `storage` has the following immutable properties:

| Property      | Type          |              |     Description |
| --------------|---------------|--------------|-----------------|
| byte-size~         | ulong         | runtime      | the number of bytes in the `storage`. This is immutable.|
| base-ptr~     | voidp          | runtime      | the voidp pointer of the storage. |
| address-space~ | address-space | compile-time | one of `:global`, `:local`, `:constant` |



The `byte-size~` property for a `storage` is sometimes known at compile time, but is most often a runtime property.  The `base-ptr~` is most definitely a runtime property. 
However the other properties are all known and evaluable at compile time. 



