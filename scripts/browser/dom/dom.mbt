///|
pub fn[T] value(x : T) -> @js.Value {
  @js.Value::cast_from(x)
}

///|
extern "js" fn reflect_apply(
  f : @js.Value,
  receiver : @js.Value,
  args : @js.Value,
) -> @js.Value = "Reflect.apply"

///|
pub fn[R] invoke(
  receiver : @js.Value,
  key : String,
  args : FixedArray[@js.Value],
) -> R {
  reflect_apply(receiver.get_with_string(key), receiver, value(args)).cast()
}

///|
pub fn document() -> @js.Value {
  @js.globalThis.get_with_string("document")
}

///|
pub fn get(id : String) -> @js.Value {
  invoke(document(), "getElementById", [value(id)])
}

///|
pub fn elements(selector : String) -> Array[@js.Value] {
  let list : @js.Value = invoke(document(), "querySelectorAll", [
    value(selector),
  ])
  Array::makei(list.get_with_string("length"), i => list.get_with_index(i))
}

///|
pub fn listen(node : @js.Value, event : String, callback : () -> Unit) -> Unit {
  invoke(node, "addEventListener", [value(event), value(callback)])
}

///|
pub fn on(id : String, event : String, callback : () -> Unit) -> Unit {
  listen(get(id), event, callback)
}

///|
pub fn input(id : String) -> String {
  get(id).get_with_string("value")
}

///|
pub fn set(id : String, text : String) -> Unit {
  get(id).set_with_string("value", text)
}

///|
pub fn content(id : String, text : String) -> Unit {
  get(id).set_with_string("textContent", text)
}

///|
pub fn lower(s : String) -> String {
  invoke(value(s), "toLowerCase", [])
}
