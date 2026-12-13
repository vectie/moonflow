function _M0TPB13StringBuilder(param0) {
  this.val = param0;
}
class $PanicError extends Error {}
function $panic(message) {
  throw new $PanicError(message);
}
function _M0TPC16string10StringView(param0, param1, param2) {
  this.str = param0;
  this.start = param1;
  this.end = param2;
}
var _M0FPB19int__to__string__js = (x, radix) => {
  return x.toString(radix);
};
function $oob() {
  throw new Error("Index out of bounds");
}
function $make_array_len_and_init(a, b) {
  const arr = new Array(a);
  arr.fill(b);
  return arr;
}
var _M0FPB13js__index__of = (s, start, end, p) => {
  if (end - start < p.length) return -1;
  if (end === s.length) return s.indexOf(p, start);
  const i = s.substring(start, end).indexOf(p);
  return i < 0 ? i : start + i;
};
var _M0FPB13js__substring = (s, start, end) => start === 0 && end === s.length ? s : s.substring(start, end);
var _M0FPB22js__code__unit__string = (c) => String.fromCharCode(c);
function _M0TPB5ArrayGRP56vectie8moonflow7scripts7browser7history3RowE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
function _M0TPB5ArrayGRP319moonbit_2dcommunity7rabbita2js5ValueE(param0, param1) {
  this.buf = param0;
  this.len = param1;
}
var _M0FP319moonbit_2dcommunity7rabbita2js15get__globalThis = () => globalThis;
var _M0MP319moonbit_2dcommunity7rabbita2js5Value8get__ffi = (obj, key) => obj[key];
var _M0MP319moonbit_2dcommunity7rabbita2js5Value8set__ffi = (obj, key, value) => { obj[key] = value };
var _M0FP56vectie8moonflow7scripts7browser3dom14reflect__apply = Reflect.apply;
function _M0TP56vectie8moonflow7scripts7browser7history3Row(param0, param1, param2) {
  this.item = param0;
  this.kind = param1;
  this.text = param2;
}
var _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger = { method_0: _M0IPB13StringBuilderPB6Logger13write__string, method_1: _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE, method_2: _M0IPB13StringBuilderPB6Logger11write__view, method_3: _M0IPB13StringBuilderPB6Logger11write__char, method_4: _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE, method_5: _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE };
var _M0FP319moonbit_2dcommunity7rabbita2js10globalThis = _M0FP319moonbit_2dcommunity7rabbita2js15get__globalThis();
var _M0MPC16string10StringView4findN6constrS145 = 0;
function _M0MPB13StringBuilder13write__objectGiE(self, obj) {
  _M0IP016_24default__implPB4Show6outputGiE(obj, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPB13StringBuilder21StringBuilder_2einner(capacity) {
  return capacity >= 0 ? new _M0TPB13StringBuilder("") : $panic("capacity must be non-negative");
}
function _M0IPB13StringBuilderPB6Logger11write__char(self, ch) {
  self.val = `${self.val}${String.fromCodePoint(ch)}`;
}
function _M0IPB13StringBuilderPB6Logger13write__string(self, str) {
  self.val = `${self.val}${str}`;
}
function _M0IP016_24default__implPB6Logger28write__string__interpolationGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0IP016_24default__implPB6Logger5writeGRPB13StringBuilderE(self, show) {
  show.method_table.method_0(show.self, { self: self, method_table: _M0FP092moonbitlang_2fcore_2fbuiltin_2fStringBuilder_24as_24_40moonbitlang_2fcore_2fbuiltin_2eLogger });
}
function _M0MPC16string6String21clamped__view_2einner(self, start, end) {
  const len = self.length;
  let lo;
  if (start <= 0) {
    lo = 0;
  } else {
    if (start >= len) {
      lo = len;
    } else {
      let _tmp;
      const _p = self.charCodeAt(start);
      if (_p >= 56320 && _p <= 57343) {
        const _p$2 = self.charCodeAt(start - 1 | 0);
        _tmp = _p$2 >= 55296 && _p$2 <= 56319;
      } else {
        _tmp = false;
      }
      if (_tmp) {
        lo = start + 1 | 0;
      } else {
        lo = start;
      }
    }
  }
  let hi;
  if (end === undefined) {
    hi = len;
  } else {
    const _Some = end;
    const _e = _Some;
    if (_e <= 0) {
      hi = 0;
    } else {
      if (_e >= len) {
        hi = len;
      } else {
        let _tmp;
        const _p = self.charCodeAt(_e);
        if (_p >= 56320 && _p <= 57343) {
          const _p$2 = self.charCodeAt(_e - 1 | 0);
          _tmp = _p$2 >= 55296 && _p$2 <= 56319;
        } else {
          _tmp = false;
        }
        if (_tmp) {
          hi = _e - 1 | 0;
        } else {
          hi = _e;
        }
      }
    }
  }
  return lo >= hi ? new _M0TPC16string10StringView(self, lo, lo) : new _M0TPC16string10StringView(self, lo, hi);
}
function _M0IP016_24default__implPB6Logger16write__substringGRPB13StringBuilderE(self, value, start, len) {
  _M0IPB13StringBuilderPB6Logger11write__view(self, _M0MPC16string6String21clamped__view_2einner(value, start, start + len | 0));
}
function _M0IP016_24default__implPB4Show6outputGiE(self, logger) {
  logger.method_table.method_0(logger.self, _M0IPC13int3IntPB4Show10to__string(self));
}
function _M0MPC13int3Int18to__string_2einner(self, radix) {
  return _M0FPB19int__to__string__js(self, radix);
}
function _M0MPC16string10StringView9to__owned(self) {
  return self.str.substring(self.start, self.end);
}
function _M0IPB13StringBuilderPB6Logger11write__view(self, str) {
  self.val = `${self.val}${_M0MPC16string10StringView9to__owned(str)}`;
}
function _M0FPB19kmp__failure__table(pattern) {
  const m = pattern.end - pattern.start | 0;
  const table = $make_array_len_and_init(m, 0);
  let k = 0;
  let _tmp = 1;
  while (true) {
    const i = _tmp;
    if (i < m) {
      const c = pattern.str.charCodeAt(pattern.start + i | 0);
      while (true) {
        if (k > 0 && c !== pattern.str.charCodeAt(pattern.start + k | 0)) {
          const _tmp$2 = k - 1 | 0;
          k = _tmp$2 >>> 0 < table.length ? table[_tmp$2] : $oob();
          continue;
        } else {
          break;
        }
      }
      if (c === pattern.str.charCodeAt(pattern.start + k | 0)) {
        k = k + 1 | 0;
      }
      if (i >>> 0 < table.length) {
        table[i] = k;
      } else {
        $oob();
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return table;
}
function _M0FPB24find__pattern__kmp__from(target, pattern, start) {
  const n = target.end - target.start | 0;
  const m = pattern.end - pattern.start | 0;
  const table = _M0FPB19kmp__failure__table(pattern);
  let k = 0;
  let _tmp = start;
  while (true) {
    const i = _tmp;
    if (i < n) {
      const c = target.str.charCodeAt(target.start + i | 0);
      while (true) {
        if (k > 0 && c !== pattern.str.charCodeAt(pattern.start + k | 0)) {
          const _tmp$2 = k - 1 | 0;
          k = _tmp$2 >>> 0 < table.length ? table[_tmp$2] : $oob();
          continue;
        } else {
          break;
        }
      }
      if (c === pattern.str.charCodeAt(pattern.start + k | 0)) {
        k = k + 1 | 0;
      }
      if (k === m) {
        return (i - m | 0) + 1 | 0;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return undefined;
}
function _M0FPB36find__two__anchor__candidate__scalar(data, start, candidate_end, first, last_offset, last) {
  let _tmp = start;
  while (true) {
    const pos = _tmp;
    if (pos < candidate_end) {
      if (data.charCodeAt(pos) === first && data.charCodeAt(pos + last_offset | 0) === last) {
        return pos;
      }
      _tmp = pos + 1 | 0;
      continue;
    } else {
      return -1;
    }
  }
}
function _M0FPB42find__two__anchor__candidate__from__string(data, start, candidate_end, first, last_offset, last) {
  return _M0FPB36find__two__anchor__candidate__scalar(data, start, candidate_end, first, last_offset, last);
}
function _M0FPB21string__ranges__equal(left, left_start, right, right_start, length) {
  let _tmp = 0;
  while (true) {
    const i = _tmp;
    if (i < length) {
      if (left.charCodeAt(left_start + i | 0) !== right.charCodeAt(right_start + i | 0)) {
        return false;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return true;
}
function _M0FPB22find__by__two__anchors(target, pattern) {
  const target_len = target.end - target.start | 0;
  const pattern_len = pattern.end - pattern.start | 0;
  const target_start = target.start;
  const pattern_start = pattern.start;
  const last_offset = pattern_len - 1 | 0;
  const candidate_end = ((target_start + target_len | 0) - pattern_len | 0) + 1 | 0;
  const first = pattern.str.charCodeAt(pattern.start);
  const last = pattern.str.charCodeAt(pattern.start + last_offset | 0);
  const middle_len = last_offset - 1 | 0;
  let _tmp = target_start;
  let _tmp$2 = 0;
  while (true) {
    const pos = _tmp;
    const failures = _tmp$2;
    if (pos < candidate_end) {
      const found = _M0FPB42find__two__anchor__candidate__from__string(target.str, pos, candidate_end, first, last_offset, last);
      if (found < 0) {
        return undefined;
      }
      if (_M0FPB21string__ranges__equal(target.str, found + 1 | 0, pattern.str, pattern_start + 1 | 0, middle_len)) {
        return found - target_start | 0;
      }
      const failures$2 = failures + 1 | 0;
      const scanned = found - target_start | 0;
      if (failures$2 > 64 || failures$2 > (4 + (scanned / 8 | 0) | 0)) {
        return _M0FPB24find__pattern__kmp__from(target, pattern, scanned + 1 | 0);
      }
      _tmp = found + 1 | 0;
      _tmp$2 = failures$2;
      continue;
    } else {
      return undefined;
    }
  }
}
function _M0FPB13find__pattern(target, pattern) {
  if ((pattern.end - pattern.start | 0) <= 250) {
    const target_start = target.start;
    const pattern_start = pattern.start;
    const found = _M0FPB13js__index__of(target.str, target_start, target_start + (target.end - target.start | 0) | 0, _M0FPB13js__substring(pattern.str, pattern_start, pattern_start + (pattern.end - pattern.start | 0) | 0));
    return found < 0 ? undefined : found - target_start | 0;
  } else {
    return _M0FPB22find__by__two__anchors(target, pattern);
  }
}
function _M0FPB24find__code__unit__scalar(data, start, end, code) {
  let _tmp = start;
  while (true) {
    const pos = _tmp;
    if (pos < end) {
      if (data.charCodeAt(pos) === code) {
        return pos;
      }
      _tmp = pos + 1 | 0;
      continue;
    } else {
      return -1;
    }
  }
}
function _M0FPB30find__code__unit__from__string(data, start, end, code) {
  return (end - start | 0) <= 8 ? _M0FPB24find__code__unit__scalar(data, start, end, code) : _M0FPB13js__index__of(data, start, end, _M0FPB22js__code__unit__string(code));
}
function _M0FPB28find__code__unit__from__view(target, start, end, code) {
  const target_start = target.start;
  const found = _M0FPB30find__code__unit__from__string(target.str, target_start + start | 0, target_start + end | 0, code);
  return found < 0 ? -1 : found - target_start | 0;
}
function _M0MPC16string10StringView16find__code__unit(self, code) {
  const found = _M0FPB28find__code__unit__from__view(self, 0, self.end - self.start | 0, code);
  return found < 0 ? undefined : found;
}
function _M0MPC16string10StringView4find(self, str) {
  const pattern_len = str.end - str.start | 0;
  switch (pattern_len) {
    case 0: {
      return _M0MPC16string10StringView4findN6constrS145;
    }
    case 1: {
      return _M0MPC16string10StringView16find__code__unit(self, str.str.charCodeAt(str.start));
    }
    default: {
      return pattern_len > (self.end - self.start | 0) ? undefined : _M0FPB13find__pattern(self, str);
    }
  }
}
function _M0FPB36string__contains__code__unit__scalar(str, start, end, code) {
  let _tmp = start;
  while (true) {
    const i = _tmp;
    if (i < end) {
      if (str.charCodeAt(i) === code) {
        return true;
      }
      _tmp = i + 1 | 0;
      continue;
    } else {
      break;
    }
  }
  return false;
}
function _M0FPB28string__contains__code__unit(str, start, end, code) {
  return _M0FPB36string__contains__code__unit__scalar(str, start, end, code);
}
function _M0MPC16string10StringView20contains__code__unit(self, code) {
  return _M0FPB28string__contains__code__unit(self.str, self.start, self.end, code);
}
function _M0MPC16string10StringView8contains(self, str) {
  const _bind = str.end - str.start | 0;
  switch (_bind) {
    case 0: {
      return true;
    }
    case 1: {
      return _M0MPC16string10StringView20contains__code__unit(self, str.str.charCodeAt(str.start));
    }
    default: {
      const _bind$2 = _M0MPC16string10StringView4find(self, str);
      return !(_bind$2 === undefined);
    }
  }
}
function _M0MPC16string6String8contains(self, str) {
  return _M0MPC16string10StringView8contains(new _M0TPC16string10StringView(self, 0, self.length), str);
}
function _M0IPC13int3IntPB4Show10to__string(self) {
  return _M0MPC13int3Int18to__string_2einner(self, 10);
}
function _M0MPC15array5Array20unsafe__make__uninitGRP56vectie8moonflow7scripts7browser7history3RowE(len) {
  return new _M0TPB5ArrayGRP56vectie8moonflow7scripts7browser7history3RowE(new Array(len), len);
}
function _M0MPC15array5Array20unsafe__make__uninitGRP319moonbit_2dcommunity7rabbita2js5ValueE(len) {
  return new _M0TPB5ArrayGRP319moonbit_2dcommunity7rabbita2js5ValueE(new Array(len), len);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGiE(self, key) {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value8get__ffi(self, key);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGsE(self, key) {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value8get__ffi(self, key);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(self, key) {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value8get__ffi(self, key);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value16get__with__indexGRP319moonbit_2dcommunity7rabbita2js5ValueE(self, index) {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value8get__ffi(self, index);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGsE(self, key, value) {
  _M0MP319moonbit_2dcommunity7rabbita2js5Value8set__ffi(self, key, value);
}
function _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGbE(self, key, value) {
  _M0MP319moonbit_2dcommunity7rabbita2js5Value8set__ffi(self, key, value);
}
function _M0FP56vectie8moonflow7scripts7browser3dom6invokeGsE(receiver, key, args) {
  return _M0FP56vectie8moonflow7scripts7browser3dom14reflect__apply(_M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(receiver, key), receiver, args);
}
function _M0FP56vectie8moonflow7scripts7browser3dom6invokeGuE(receiver, key, args) {
  _M0FP56vectie8moonflow7scripts7browser3dom14reflect__apply(_M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(receiver, key), receiver, args);
}
function _M0FP56vectie8moonflow7scripts7browser3dom6invokeGRP319moonbit_2dcommunity7rabbita2js5ValueE(receiver, key, args) {
  return _M0FP56vectie8moonflow7scripts7browser3dom14reflect__apply(_M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(receiver, key), receiver, args);
}
function _M0FP56vectie8moonflow7scripts7browser3dom8document() {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(_M0FP319moonbit_2dcommunity7rabbita2js10globalThis, "document");
}
function _M0FP56vectie8moonflow7scripts7browser3dom3get(id) {
  return _M0FP56vectie8moonflow7scripts7browser3dom6invokeGRP319moonbit_2dcommunity7rabbita2js5ValueE(_M0FP56vectie8moonflow7scripts7browser3dom8document(), "getElementById", [id]);
}
function _M0FP56vectie8moonflow7scripts7browser3dom8elements(selector) {
  const list = _M0FP56vectie8moonflow7scripts7browser3dom6invokeGRP319moonbit_2dcommunity7rabbita2js5ValueE(_M0FP56vectie8moonflow7scripts7browser3dom8document(), "querySelectorAll", [selector]);
  const _p = _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGiE(list, "length");
  if (_p <= 0) {
    return new _M0TPB5ArrayGRP319moonbit_2dcommunity7rabbita2js5ValueE([], 0);
  } else {
    const _p$2 = _M0MPC15array5Array20unsafe__make__uninitGRP319moonbit_2dcommunity7rabbita2js5ValueE(_p);
    let _tmp = 0;
    while (true) {
      const _p$3 = _tmp;
      if (_p$3 < _p) {
        const _p$4 = _M0MP319moonbit_2dcommunity7rabbita2js5Value16get__with__indexGRP319moonbit_2dcommunity7rabbita2js5ValueE(list, _p$3);
        _p$2.buf[_p$3] = _p$4;
        _tmp = _p$3 + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    return _p$2;
  }
}
function _M0FP56vectie8moonflow7scripts7browser3dom6listen(node, event, callback) {
  _M0FP56vectie8moonflow7scripts7browser3dom6invokeGuE(node, "addEventListener", [event, callback]);
}
function _M0FP56vectie8moonflow7scripts7browser3dom2on(id, event, callback) {
  _M0FP56vectie8moonflow7scripts7browser3dom6listen(_M0FP56vectie8moonflow7scripts7browser3dom3get(id), event, callback);
}
function _M0FP56vectie8moonflow7scripts7browser3dom5input(id) {
  return _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGsE(_M0FP56vectie8moonflow7scripts7browser3dom3get(id), "value");
}
function _M0FP56vectie8moonflow7scripts7browser3dom3set(id, text) {
  _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGsE(_M0FP56vectie8moonflow7scripts7browser3dom3get(id), "value", text);
}
function _M0FP56vectie8moonflow7scripts7browser3dom7content(id, text) {
  _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGsE(_M0FP56vectie8moonflow7scripts7browser3dom3get(id), "textContent", text);
}
function _M0FP56vectie8moonflow7scripts7browser3dom5lower(s) {
  return _M0FP56vectie8moonflow7scripts7browser3dom6invokeGsE(s, "toLowerCase", []);
}
(() => {
  const raw = _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGsE(_M0FP56vectie8moonflow7scripts7browser3dom3get("timeline-data"), "textContent");
  const values = _M0FP56vectie8moonflow7scripts7browser3dom6invokeGRP319moonbit_2dcommunity7rabbita2js5ValueE(_M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGRP319moonbit_2dcommunity7rabbita2js5ValueE(_M0FP319moonbit_2dcommunity7rabbita2js10globalThis, "JSON"), "parse", [raw]);
  const _p = _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGiE(values, "length");
  let rows;
  if (_p <= 0) {
    rows = new _M0TPB5ArrayGRP56vectie8moonflow7scripts7browser7history3RowE([], 0);
  } else {
    const _p$2 = _M0MPC15array5Array20unsafe__make__uninitGRP56vectie8moonflow7scripts7browser7history3RowE(_p);
    let _tmp = 0;
    while (true) {
      const _p$3 = _tmp;
      if (_p$3 < _p) {
        const _p$4 = _M0MP319moonbit_2dcommunity7rabbita2js5Value16get__with__indexGRP319moonbit_2dcommunity7rabbita2js5ValueE(values, _p$3);
        const _p$5 = new _M0TP56vectie8moonflow7scripts7browser7history3Row(_M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGiE(_p$4, "item"), _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGiE(_p$4, "kind"), _M0MP319moonbit_2dcommunity7rabbita2js5Value17get__with__stringGsE(_p$4, "text"));
        _p$2.buf[_p$3] = _p$5;
        _tmp = _p$3 + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    rows = _p$2;
  }
  const cards = _M0FP56vectie8moonflow7scripts7browser3dom8elements("article[data-index]");
  if (cards.len === rows.len) {
    const _p$2 = _M0MPC15array5Array20unsafe__make__uninitGRP56vectie8moonflow7scripts7browser7history3RowE(rows.len);
    const _p$3 = rows.len;
    const _p$4 = rows.buf;
    let _tmp = 0;
    while (true) {
      const _p$5 = _tmp;
      if (_p$5 < _p$3) {
        const _p$6 = _p$4[_p$5];
        const _p$7 = _M0FP56vectie8moonflow7scripts7browser3dom5lower(_p$6.text);
        _p$2.buf[_p$5] = _p$7;
        _tmp = _p$5 + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    const search = _p$2;
    const update = () => {
      const query = _M0FP56vectie8moonflow7scripts7browser3dom5lower(_M0FP56vectie8moonflow7scripts7browser3dom5input("search"));
      const item = _M0FP56vectie8moonflow7scripts7browser3dom5input("item");
      const kind = _M0FP56vectie8moonflow7scripts7browser3dom5input("kind");
      let count = 0;
      const _bind = rows.len;
      const _bind$2 = rows.buf;
      let _tmp$2 = 0;
      while (true) {
        const i = _tmp$2;
        if (i < _bind) {
          const row = _bind$2[i];
          let show;
          if (item === "" || item === _M0MPC13int3Int18to__string_2einner(row.item, 10)) {
            let _tmp$3;
            if (kind === "" || kind === _M0MPC13int3Int18to__string_2einner(row.kind, 10)) {
              if (i < 0 || i >= search.len) {
                $panic();
              }
              _tmp$3 = _M0MPC16string6String8contains(search.buf[i], new _M0TPC16string10StringView(query, 0, query.length));
            } else {
              _tmp$3 = false;
            }
            show = _tmp$3;
          } else {
            show = false;
          }
          if (i < 0 || i >= cards.len) {
            $panic();
          }
          _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGbE(cards.buf[i], "hidden", !show);
          if (show) {
            count = count + 1 | 0;
          }
          _tmp$2 = i + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      const _string_builder = _M0MPB13StringBuilder21StringBuilder_2einner(8);
      _M0MPB13StringBuilder13write__objectGiE(_string_builder, count);
      const _p$5 = " of ";
      _string_builder.val = `${_string_builder.val}${_p$5}`;
      _M0MPB13StringBuilder13write__objectGiE(_string_builder, rows.len);
      const _p$6 = " events";
      _string_builder.val = `${_string_builder.val}${_p$6}`;
      _M0FP56vectie8moonflow7scripts7browser3dom7content("count", _string_builder.val);
      _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGbE(_M0FP56vectie8moonflow7scripts7browser3dom3get("empty"), "hidden", count !== 0);
    };
    let _bind_buf = ["item", "kind", "search"];
    let _bind_len = 3;
    const _bind = _bind_len;
    const _bind$2 = _bind_buf;
    let _tmp$2 = 0;
    while (true) {
      const _ = _tmp$2;
      if (_ < _bind) {
        const key = _bind$2[_];
        _M0FP56vectie8moonflow7scripts7browser3dom2on(key, "input", update);
        _tmp$2 = _ + 1 | 0;
        continue;
      } else {
        break;
      }
    }
    _M0FP56vectie8moonflow7scripts7browser3dom2on("reset", "click", () => {
      let _bind_buf$2 = ["item", "kind", "search"];
      let _bind_len$2 = 3;
      const _bind$3 = _bind_len$2;
      const _bind$4 = _bind_buf$2;
      let _tmp$3 = 0;
      while (true) {
        const _ = _tmp$3;
        if (_ < _bind$3) {
          const key = _bind$4[_];
          _M0FP56vectie8moonflow7scripts7browser3dom3set(key, "");
          _tmp$3 = _ + 1 | 0;
          continue;
        } else {
          break;
        }
      }
      update();
    });
    const _tmp$3 = _M0FP56vectie8moonflow7scripts7browser3dom8document();
    const _p$5 = "nav";
    const nav = _M0FP56vectie8moonflow7scripts7browser3dom6invokeGRP319moonbit_2dcommunity7rabbita2js5ValueE(_tmp$3, "querySelector", [_p$5]);
    _M0MP319moonbit_2dcommunity7rabbita2js5Value17set__with__stringGbE(nav, "hidden", false);
    update();
    return;
  } else {
    return;
  }
})();
