var mdictBridge = (() => {
  var __getOwnPropNames = Object.getOwnPropertyNames;
  var __esm = (fn, res, err2) => function __init() {
    if (err2) throw err2[0];
    try {
      return fn && (res = (0, fn[__getOwnPropNames(fn)[0]])(fn = 0)), res;
    } catch (e) {
      throw err2 = [e], e;
    }
  };
  var __commonJS = (cb, mod) => function __require() {
    try {
      return mod || (0, cb[__getOwnPropNames(cb)[0]])((mod = { exports: {} }).exports, mod), mod.exports;
    } catch (e) {
      throw mod = 0, e;
    }
  };

  // lzo1x.ts
  var lzo1x, lzo1x_default;
  var init_lzo1x = __esm({
    "lzo1x.ts"() {
      lzo1x = function lzo1x2() {
        function _lzo1x() {
        }
        _lzo1x.prototype = {
          blockSize: 4096,
          OK: 0,
          INPUT_OVERRUN: -4,
          OUTPUT_OVERRUN: -5,
          LOOKBEHIND_OVERRUN: -6,
          EOF_FOUND: -999,
          buf: null,
          buf32: null,
          out: null,
          out32: null,
          cbl: 0,
          ip_end: 0,
          op_end: 0,
          t: 0,
          ip: 0,
          op: 0,
          m_pos: 0,
          skipToFirstLiteralFun: false,
          ctzl(v) {
            let c;
            if (v & 1) {
              c = 0;
            } else {
              c = 1;
              if ((v & 65535) === 0) {
                v >>= 16;
                c += 16;
              }
              if ((v & 255) === 0) {
                v >>= 8;
                c += 8;
              }
              if ((v & 15) === 0) {
                v >>= 4;
                c += 4;
              }
              if ((v & 3) === 0) {
                v >>= 2;
                c += 2;
              }
              c -= v & 1;
            }
            return c;
          },
          extendBuffer() {
            const newBuffer = new Uint8Array(this.cbl + this.blockSize);
            newBuffer.set(this.out);
            this.out = newBuffer;
            this.out32 = new Uint32Array(this.out.buffer);
            this.state.outputBuffer = this.out;
            this.cbl = this.out.length;
          },
          eof_found() {
            return this.ip === this.ip_end ? 0 : this.ip < this.ip_end ? -8 : -4;
          },
          match_next() {
            while (this.op + 3 > this.cbl) {
              this.extendBuffer();
            }
            this.out[this.op++] = this.buf[this.ip++];
            if (this.t > 1) {
              this.out[this.op++] = this.buf[this.ip++];
              if (this.t > 2) {
                this.out[this.op++] = this.buf[this.ip++];
              }
            }
            this.t = this.buf[this.ip++];
          },
          match_done() {
            this.t = this.buf[this.ip - 2] & 3;
            return this.t;
          },
          copy_match() {
            this.t += 2;
            while (this.op + this.t > this.cbl) {
              this.extendBuffer();
            }
            if (this.t > 4 && this.op % 4 === this.m_pos % 4) {
              while (this.op % 4 > 0) {
                this.out[this.op++] = this.out[this.m_pos++];
                this.t--;
              }
              while (this.t > 4) {
                this.out32[0 | this.op / 4] = this.out32[0 | this.m_pos / 4];
                this.op += 4;
                this.m_pos += 4;
                this.t -= 4;
              }
            }
            do {
              this.out[this.op++] = this.out[this.m_pos++];
            } while (--this.t > 0);
          },
          copy_from_buf() {
            while (this.op + this.t > this.cbl) {
              this.extendBuffer();
            }
            if (this.t > 4 && this.op % 4 === this.ip % 4) {
              while (this.op % 4 > 0) {
                this.out[this.op++] = this.buf[this.ip++];
                this.t--;
              }
              while (this.t > 4) {
                this.out32[0 | this.op / 4] = this.buf32[0 | this.ip / 4];
                this.op += 4;
                this.ip += 4;
                this.t -= 4;
              }
            }
            do {
              this.out[this.op++] = this.buf[this.ip++];
            } while (--this.t > 0);
          },
          match() {
            for (; ; ) {
              if (this.t >= 64) {
                this.m_pos = this.op - 1;
                this.m_pos -= this.t >> 2 & 7;
                this.m_pos -= this.buf[this.ip++] << 3;
                this.t = (this.t >> 5) - 1;
                this.copy_match();
                if (this.match_done() === 0) {
                  break;
                } else {
                  this.match_next();
                  continue;
                }
              } else if (this.t >= 32) {
                this.t &= 31;
                if (this.t === 0) {
                  while (this.buf[this.ip] === 0) {
                    this.t += 255;
                    this.ip++;
                  }
                  this.t += 31 + this.buf[this.ip++];
                }
                this.m_pos = this.op - 1;
                this.m_pos -= (this.buf[this.ip] >> 2) + (this.buf[this.ip + 1] << 6);
                this.ip += 2;
              } else if (this.t >= 16) {
                this.m_pos = this.op;
                this.m_pos -= (this.t & 8) << 11;
                this.t &= 7;
                if (this.t === 0) {
                  while (this.buf[this.ip] === 0) {
                    this.t += 255;
                    this.ip++;
                  }
                  this.t += 7 + this.buf[this.ip++];
                }
                this.m_pos -= (this.buf[this.ip] >> 2) + (this.buf[this.ip + 1] << 6);
                this.ip += 2;
                if (this.m_pos === this.op) {
                  this.state.outputBuffer = this.state.outputBuffer.subarray(
                    0,
                    this.op
                  );
                  return this.EOF_FOUND;
                }
                this.m_pos -= 16384;
              } else {
                this.m_pos = this.op - 1;
                this.m_pos -= this.t >> 2;
                this.m_pos -= this.buf[this.ip++] << 2;
                while (this.op + 2 > this.cbl) {
                  this.extendBuffer();
                }
                this.out[this.op++] = this.out[this.m_pos++];
                this.out[this.op++] = this.out[this.m_pos];
                if (this.match_done() === 0) {
                  break;
                } else {
                  this.match_next();
                  continue;
                }
              }
              this.copy_match();
              if (this.match_done() === 0) {
                break;
              }
              this.match_next();
            }
            return this.OK;
          },
          decompress(state) {
            this.state = state;
            this.buf = this.state.inputBuffer;
            const buf_4b = new Uint8Array(
              this.buf.length + (4 - this.buf.length % 4)
            );
            buf_4b.set(this.buf);
            this.buf32 = new Uint32Array(buf_4b.buffer);
            this.out = new Uint8Array(
              this.buf.length + (this.blockSize - this.buf.length % this.blockSize)
            );
            this.out32 = new Uint32Array(this.out.buffer);
            this.cbl = this.out.length;
            this.state.outputBuffer = this.out;
            this.ip_end = this.buf.length;
            this.op_end = this.out.length;
            this.t = 0;
            this.ip = 0;
            this.op = 0;
            this.m_pos = 0;
            this.skipToFirstLiteralFun = false;
            if (this.buf[this.ip] > 17) {
              this.t = this.buf[this.ip++] - 17;
              if (this.t < 4) {
                this.match_next();
                const ret = this.match();
                if (ret !== this.OK) {
                  return ret === this.EOF_FOUND ? this.OK : ret;
                }
              } else {
                this.copy_from_buf();
                this.skipToFirstLiteralFun = true;
              }
            }
            for (; ; ) {
              if (!this.skipToFirstLiteralFun) {
                this.t = this.buf[this.ip++];
                if (this.t >= 16) {
                  const ret2 = this.match();
                  if (ret2 !== this.OK) {
                    return ret2 === this.EOF_FOUND ? this.OK : ret2;
                  }
                  continue;
                }
                if (this.t === 0) {
                  while (this.buf[this.ip] === 0) {
                    this.t += 255;
                    this.ip++;
                  }
                  this.t += 15 + this.buf[this.ip++];
                }
                this.t += 3;
                this.copy_from_buf();
              } else {
                this.skipToFirstLiteralFun = false;
              }
              this.t = this.buf[this.ip++];
              if (this.t < 16) {
                this.m_pos = this.op - (1 + 2048);
                this.m_pos -= this.t >> 2;
                this.m_pos -= this.buf[this.ip++] << 2;
                while (this.op + 3 > this.cbl) {
                  this.extendBuffer();
                }
                this.out[this.op++] = this.out[this.m_pos++];
                this.out[this.op++] = this.out[this.m_pos++];
                this.out[this.op++] = this.out[this.m_pos];
                if (this.match_done() === 0) {
                  continue;
                } else {
                  this.match_next();
                }
              }
              const ret = this.match();
              if (ret !== this.OK) {
                return ret === this.EOF_FOUND ? this.OK : ret;
              }
            }
            return this.OK;
          },
          _compressCore(in_len, ti) {
            const ip_start = this.ip;
            const ip_end = this.ip + in_len - 20;
            let ii = this.ip;
            this.ip += ti < 4 ? 4 - ti : 0;
            let m_pos = 0;
            let m_off = 0;
            let m_len = 0;
            let dv_hi = 0;
            let dv_lo = 0;
            let dindex = 0;
            this.ip += 1 + (this.ip - ii >> 5);
            for (; ; ) {
              if (this.ip >= ip_end) {
                break;
              }
              dv_lo = this.buf[this.ip] | this.buf[this.ip + 1] << 8;
              dv_hi = this.buf[this.ip + 2] | this.buf[this.ip + 3] << 8;
              dindex = ((dv_lo * 17053 >>> 16) + dv_hi * 17053 + dv_lo * 6180 & 65535) >>> 2;
              m_pos = ip_start + this.dict[dindex];
              this.dict[dindex] = this.ip - ip_start;
              if ((dv_hi << 16) + dv_lo != (this.buf[m_pos] | this.buf[m_pos + 1] << 8 | this.buf[m_pos + 2] << 16 | this.buf[m_pos + 3] << 24)) {
                this.ip += 1 + (this.ip - ii >> 5);
                continue;
              }
              ii -= ti;
              ti = 0;
              let t = this.ip - ii;
              if (t !== 0) {
                if (t <= 3) {
                  this.out[this.op - 2] |= t;
                  do {
                    this.out[this.op++] = this.buf[ii++];
                  } while (--t > 0);
                } else {
                  if (t <= 18) {
                    this.out[this.op++] = t - 3;
                  } else {
                    let tt = t - 18;
                    this.out[this.op++] = 0;
                    while (tt > 255) {
                      tt -= 255;
                      this.out[this.op++] = 0;
                    }
                    this.out[this.op++] = tt;
                  }
                  do {
                    this.out[this.op++] = this.buf[ii++];
                  } while (--t > 0);
                }
              }
              m_len = 4;
              if (this.buf[this.ip + m_len] === this.buf[m_pos + m_len]) {
                do {
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  m_len += 1;
                  if (this.buf[this.ip + m_len] !== this.buf[m_pos + m_len]) {
                    break;
                  }
                  if (this.ip + m_len >= ip_end) {
                    break;
                  }
                } while (this.buf[this.ip + m_len] === this.buf[m_pos + m_len]);
              }
              m_off = this.ip - m_pos;
              this.ip += m_len;
              ii = this.ip;
              if (m_len <= 8 && m_off <= 2048) {
                m_off -= 1;
                this.out[this.op++] = m_len - 1 << 5 | (m_off & 7) << 2;
                this.out[this.op++] = m_off >> 3;
              } else if (m_off <= 16384) {
                m_off -= 1;
                if (m_len <= 33) {
                  this.out[this.op++] = 32 | m_len - 2;
                } else {
                  m_len -= 33;
                  this.out[this.op++] = 32;
                  while (m_len > 255) {
                    m_len -= 255;
                    this.out[this.op++] = 0;
                  }
                  this.out[this.op++] = m_len;
                }
                this.out[this.op++] = m_off << 2;
                this.out[this.op++] = m_off >> 6;
              } else {
                m_off -= 16384;
                if (m_len <= 9) {
                  this.out[this.op++] = 16 | m_off >> 11 & 8 | m_len - 2;
                } else {
                  m_len -= 9;
                  this.out[this.op++] = 16 | m_off >> 11 & 8;
                  while (m_len > 255) {
                    m_len -= 255;
                    this.out[this.op++] = 0;
                  }
                  this.out[this.op++] = m_len;
                }
                this.out[this.op++] = m_off << 2;
                this.out[this.op++] = m_off >> 6;
              }
            }
            return in_len - (ii - ip_start - ti);
          },
          compress(state) {
            this.state = state;
            this.ip = 0;
            this.buf = this.state.inputBuffer;
            const in_len = this.buf.length;
            const max_len = in_len + Math.ceil(in_len / 16) + 64 + 3;
            this.state.outputBuffer = new Uint8Array(max_len);
            this.out = this.state.outputBuffer;
            this.op = 0;
            this.dict = new Uint32Array(16384);
            let l = in_len;
            let t = 0;
            while (l > 20) {
              const ll = l <= 49152 ? l : 49152;
              if (t + ll >> 5 <= 0) {
                break;
              }
              this.dict = new Uint32Array(16384);
              const prev_ip = this.ip;
              t = this._compressCore(ll, t);
              this.ip = prev_ip + ll;
              l -= ll;
            }
            t += l;
            if (t > 0) {
              let ii = in_len - t;
              if (this.op === 0 && t <= 238) {
                this.out[this.op++] = 17 + t;
              } else if (t <= 3) {
                this.out[this.op - 2] |= t;
              } else if (t <= 18) {
                this.out[this.op++] = t - 3;
              } else {
                let tt = t - 18;
                this.out[this.op++] = 0;
                while (tt > 255) {
                  tt -= 255;
                  this.out[this.op++] = 0;
                }
                this.out[this.op++] = tt;
              }
              do {
                this.out[this.op++] = this.buf[ii++];
              } while (--t > 0);
            }
            this.out[this.op++] = 17;
            this.out[this.op++] = 0;
            this.out[this.op++] = 0;
            this.state.outputBuffer = this.out.subarray(0, this.op);
            return this.OK;
          }
        };
        const instance = new _lzo1x();
        return {
          compress(state) {
            const result = instance.compress(state);
            if (result == 0) {
              return instance.state.outputBuffer;
            }
            return result;
          },
          decompress(state) {
            const result = instance.decompress(state);
            if (result == 0) {
              return instance.state.outputBuffer;
            }
            return result;
          }
        };
      };
      lzo1x_default = lzo1x();
    }
  });

  // lzo1x-wrapper.ts
  function decompress(buf, _initSize, _blockSize) {
    const result = lzo1x_default.decompress({
      inputBuffer: buf,
      initSize: 16e3,
      blockSize: 8192
    });
    return result;
  }
  function compress(state) {
    return lzo1x_default.compress(state);
  }
  var lzo1x_wrapper_default;
  var init_lzo1x_wrapper = __esm({
    "lzo1x-wrapper.ts"() {
      init_lzo1x();
      lzo1x_wrapper_default = { decompress, compress };
    }
  });

  // ripemd128.ts
  function asUint32Array(arr) {
    return new Uint32Array(arr);
  }
  function concat(a, b) {
    if (!a && !b) throw new Error("invalid Buffer a and b");
    if (!b || b.length === 0) return a;
    if (!a || a.length === 0) return b;
    const c = new a.constructor(a.length + b.length);
    c.set(a);
    c.set(b, a.length);
    return c;
  }
  function rotl(x2, n) {
    return x2 >>> 32 - n | x2 << n;
  }
  function ripemd128(dataBuffer) {
    let aa;
    let bb;
    let cc;
    let dd;
    let aaa;
    let bbb;
    let ccc;
    let ddd;
    let i2;
    let l;
    let r;
    let rr;
    let t;
    let tmp;
    let x2 = new Uint32Array();
    const hash = new Uint32Array([
      1732584193,
      4023233417,
      2562383102,
      271733878
    ]);
    let bytes = dataBuffer.byteLength;
    const dataUint8Array = new Uint8Array(dataBuffer);
    const padding = new Uint8Array((bytes % 64 < 56 ? 56 : 120) - bytes % 64);
    padding[0] = 128;
    const data = new Uint32Array(concat(dataUint8Array, padding).buffer);
    bytes <<= 3;
    const checkBits = new Uint8Array(8);
    new DataView(checkBits.buffer).setUint32(0, bytes, true);
    new DataView(checkBits.buffer).setUint32(4, bytes >>> 31, true);
    x2 = new Uint32Array(concat(new Uint8Array(data.buffer), checkBits).buffer);
    for (i2 = 0, t = 0, l = x2.length; i2 < l; i2 += 16, t = 0) {
      aa = aaa = hash[0];
      bb = bbb = hash[1];
      cc = ccc = hash[2];
      dd = ddd = hash[3];
      for (; t < 64; ++t) {
        r = ~~(t / 16);
        aa = rotl(
          aa + F[r](bb, cc, dd) + x2[i2 + X[r][t % 16]] + K[r],
          S[r][t % 16]
        );
        tmp = dd;
        dd = cc;
        cc = bb;
        bb = aa;
        aa = tmp;
      }
      for (; t < 128; ++t) {
        r = ~~(t / 16);
        rr = ~~((63 - t % 64) / 16);
        aaa = rotl(
          aaa + F[rr](bbb, ccc, ddd) + x2[i2 + X[r][t % 16]] + K[r],
          S[r][t % 16]
        );
        tmp = ddd;
        ddd = ccc;
        ccc = bbb;
        bbb = aaa;
        aaa = tmp;
      }
      ddd = hash[1] + cc + ddd;
      hash[1] = hash[2] + dd + aaa;
      hash[2] = hash[3] + aa + bbb;
      hash[3] = hash[0] + bb + ccc;
      hash[0] = ddd;
    }
    return new Uint8Array(hash.buffer);
  }
  var S, X, K, F;
  var init_ripemd128 = __esm({
    "ripemd128.ts"() {
      S = [
        [11, 14, 15, 12, 5, 8, 7, 9, 11, 13, 14, 15, 6, 7, 9, 8],
        // round 1
        [7, 6, 8, 13, 11, 9, 7, 15, 7, 12, 15, 9, 11, 7, 13, 12],
        // round 2
        [11, 13, 6, 7, 14, 9, 13, 15, 14, 8, 13, 6, 5, 12, 7, 5],
        // round 3
        [11, 12, 14, 15, 14, 15, 9, 8, 9, 14, 5, 6, 8, 6, 5, 12],
        // round 4
        [8, 9, 9, 11, 13, 15, 15, 5, 7, 7, 8, 11, 14, 14, 12, 6],
        // parallel round 1
        [9, 13, 15, 7, 12, 8, 9, 11, 7, 7, 12, 7, 6, 15, 13, 11],
        // parallel round 2
        [9, 7, 15, 11, 8, 6, 6, 14, 12, 13, 5, 14, 13, 13, 7, 5],
        // parallel round 3
        [15, 5, 8, 11, 14, 14, 6, 14, 6, 9, 12, 9, 12, 5, 15, 8]
        // parallel round 4
      ].map(asUint32Array);
      X = [
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
        // round 1
        [7, 4, 13, 1, 10, 6, 15, 3, 12, 0, 9, 5, 2, 14, 11, 8],
        // round 2
        [3, 10, 14, 4, 9, 15, 8, 1, 2, 7, 0, 6, 13, 11, 5, 12],
        // round 3
        [1, 9, 11, 10, 0, 8, 12, 4, 13, 3, 7, 15, 14, 5, 6, 2],
        // round 4
        [5, 14, 7, 0, 9, 2, 11, 4, 13, 6, 15, 8, 1, 10, 3, 12],
        // parallel round 1
        [6, 11, 3, 7, 0, 13, 5, 10, 14, 15, 8, 12, 4, 9, 1, 2],
        // parallel round 2
        [15, 5, 1, 3, 7, 14, 6, 9, 11, 8, 12, 2, 10, 0, 4, 13],
        // parallel round 3
        [8, 6, 4, 1, 3, 11, 15, 0, 5, 12, 2, 13, 9, 7, 10, 14]
        // parallel round 4
      ].map(asUint32Array);
      K = asUint32Array([
        0,
        // FF
        1518500249,
        // GG
        1859775393,
        // HH
        2400959708,
        // II
        1352829926,
        // III
        1548603684,
        // HHH
        1836072691,
        // GGG
        0
        // FFF
      ]);
      F = [
        function F1(x2, y, z) {
          return x2 ^ y ^ z;
        },
        function F2(x2, y, z) {
          return x2 & y | ~x2 & z;
        },
        function F3(x2, y, z) {
          return (x2 | ~y) ^ z;
        },
        function F4(x2, y, z) {
          return x2 & z | y & ~z;
        }
      ];
    }
  });

  // byte-utils.ts
  function bytesToHex(bytes, length = bytes.length) {
    let out = "";
    const n = Math.min(length, bytes.length);
    for (let i2 = 0; i2 < n; i2++) {
      const b = bytes[i2];
      out += HEX[b >>> 4 & 15] + HEX[b & 15];
    }
    return out;
  }
  function concatBytes(...arrays) {
    let total = 0;
    for (const a of arrays) total += a.length;
    const out = new Uint8Array(total);
    let off = 0;
    for (const a of arrays) {
      out.set(a, off);
      off += a.length;
    }
    return out;
  }
  function assert(cond, msg) {
    if (!cond) throw new Error(msg ?? "assertion failed");
  }
  var HEX;
  var init_byte_utils = __esm({
    "byte-utils.ts"() {
      HEX = "0123456789abcdef";
    }
  });

  // utils.ts
  function newUint8Array(buf, offset, len) {
    return new Uint8Array(buf.buffer, buf.byteOffset + offset, len);
  }
  function readUTF16(buf, offset, length) {
    return UTF_16LE_DECODER.decode(newUint8Array(buf, offset, length));
  }
  function getExtension(filename, defaultExt) {
    var _a2;
    return ((_a2 = /(?:\.([^.]+))?$/.exec(filename)) == null ? void 0 : _a2[1]) || defaultExt;
  }
  function triple_min(a, b, c) {
    const temp = a < b ? a : b;
    return temp < c ? temp : c;
  }
  function levenshteinDistance(a, b) {
    if (!a || a == void 0) {
      return 9999;
    }
    if (!b || b == void 0) {
      return 9999;
    }
    const m = a.length;
    const n = b.length;
    const dp = Array.from(
      { length: m + 1 },
      () => new Array(n + 1).fill(0)
    );
    for (let i2 = 0; i2 <= m; i2++) {
      dp[i2][0] = i2;
    }
    for (let j = 0; j <= n; j++) {
      dp[0][j] = j;
    }
    for (let i2 = 1; i2 <= m; i2++) {
      for (let j = 1; j <= n; j++) {
        if (a[i2 - 1] !== b[j - 1]) {
          dp[i2][j] = triple_min(
            1 + dp[i2 - 1][j],
            1 + dp[i2][j - 1],
            1 + dp[i2 - 1][j - 1]
          );
        } else {
          dp[i2][j] = dp[i2 - 1][j - 1];
        }
      }
    }
    return dp[m][n];
  }
  function parseHeader(header_text) {
    const headerAttr = {};
    Array.from(header_text.matchAll(/(\w+)="((.|\r|\n)*?)"/g)).forEach((tag) => {
      headerAttr[tag[1]] = unescapeEntities(tag[2]);
    });
    if (headerAttr["StyleSheet"] && typeof headerAttr["StyleSheet"] == "string") {
      const styleSheet = {};
      const lines = headerAttr["StyleSheet"].split(/[\r\n]+/g);
      for (let i2 = 0; i2 < lines.length; i2 += 3) {
        styleSheet[lines[i2]] = [lines[i2 + 1], lines[i2 + 2]];
      }
      headerAttr["StyleSheet"] = styleSheet;
    }
    return headerAttr;
  }
  function uint8BEtoNumber(bytes) {
    return bytes[0] & 255;
  }
  function uint16BEtoNumber(bytes) {
    let n = 0;
    for (let i2 = 0; i2 < 1; i2++) {
      n |= bytes[i2];
      n <<= 8;
    }
    n |= bytes[1];
    return n;
  }
  function uint32BEtoNumber(bytes) {
    let n = 0;
    for (let i2 = 0; i2 < 3; i2++) {
      n |= bytes[i2];
      n <<= 8;
    }
    n |= bytes[3];
    return n;
  }
  function uint64BEtoNumber(bytes) {
    if (bytes[1] >= 32 || bytes[0] > 0) {
      throw new Error("Error: uint64 larger than 2^53, JS may lost accuracy");
    }
    let high = 0;
    for (let i2 = 0; i2 < 3; i2++) {
      high |= bytes[i2] & 255;
      high <<= 8;
    }
    high |= bytes[3] & 255;
    high = (high & 2097151) * 4294967296;
    high += bytes[4] * 16777216;
    high += bytes[5] * 65536;
    high += bytes[6] * 256;
    high += bytes[7] & 255;
    return high;
  }
  function readNumber(bf, numfmt) {
    if (numfmt === NUMFMT_UINT32) {
      return uint32BEtoNumber(bf);
    } else if (numfmt === NUMFMT_UINT64) {
      return uint64BEtoNumber(bf);
    } else if (numfmt === NUMFMT_UINT16) {
      return uint16BEtoNumber(bf);
    } else if (numfmt === NUMFMT_UINT8) {
      return uint8BEtoNumber(bf);
    }
    return 0;
  }
  function b2n(data) {
    switch (data.length) {
      case 1:
        return uint8BEtoNumber(data);
      case 2:
        return uint16BEtoNumber(data);
      case 4:
        return uint32BEtoNumber(data);
      case 8:
        return uint64BEtoNumber(data);
    }
    return 0;
  }
  function fast_decrypt(b, key) {
    let previous = 54;
    for (let i2 = 0; i2 < b.length; ++i2) {
      const bi = b[i2];
      let t = (bi >> 4 | bi << 4) & 255;
      t = t ^ previous ^ i2 & 255 ^ key[i2 % key.length];
      previous = bi;
      b[i2] = t;
    }
    return b;
  }
  function salsa_decrypt(data, _k) {
    return data;
  }
  function mdxDecrypt(comp_block) {
    const keyinBuffer = new Uint8Array(8);
    keyinBuffer.set(comp_block.slice(4, 8), 0);
    keyinBuffer[4] = keyinBuffer[4] ^ 149;
    keyinBuffer[5] = keyinBuffer[5] ^ 54;
    keyinBuffer[6] = keyinBuffer[6] ^ 0;
    keyinBuffer[7] = keyinBuffer[7] ^ 0;
    const key = ripemd128(keyinBuffer.buffer.slice(keyinBuffer.byteOffset, keyinBuffer.byteOffset + keyinBuffer.length));
    return concatBytes(
      comp_block.subarray(0, 8),
      fast_decrypt(Uint8Array.from(comp_block.slice(8)), key)
    );
  }
  function appendBuffer(buffer1, buffer2) {
    const tmp = new Uint8Array(buffer1.byteLength + buffer2.byteLength);
    tmp.set(new Uint8Array(buffer1), 0);
    tmp.set(new Uint8Array(buffer2), buffer1.byteLength);
    return tmp;
  }
  function isTrue(v) {
    if (!v) return false;
    v = v.toLowerCase();
    return v === "yes" || v === "true";
  }
  function wordCompare(word1, word2) {
    if (!word1 || !word2) {
      throw new Error(`invalid word comparation ${word1} and ${word2}`);
    }
    if (word1 === word2) {
      return 0;
    }
    const len = word1.length > word2.length ? word2.length : word1.length;
    for (let i2 = 0; i2 < len; i2++) {
      const w1 = word1[i2];
      const w2 = word2[i2];
      if (w1 == w2) {
        continue;
      } else if (w1.toLowerCase() == w2.toLowerCase()) {
        continue;
      } else if (w1.toLowerCase() < w2.toLowerCase()) {
        return -1;
      } else if (w1.toLowerCase() > w2.toLowerCase()) {
        return 1;
      }
    }
    return word1.length < word2.length ? -1 : 1;
  }
  function unescapeEntities(text) {
    text = text.replace(/&lt;/g, "<");
    text = text.replace(/&gt;/g, ">");
    text = text.replace(/&quot;/g, '"');
    text = text.replace(/&amp;/g, "&");
    return text;
  }
  function substituteStylesheet(styleSheet, txt) {
    const txtTag = Array.from(txt.matchAll(/`(\d+)`/g));
    const txtList = Array.from(txt.split(/`\d+`/g)).slice(1);
    let styledTxt = "";
    for (let i2 = 0; i2 < txtList.length; i2++) {
      const tag = txtTag[i2];
      if (!tag) continue;
      const style = styleSheet[tag[1]];
      if (!style) continue;
      styledTxt += style[0] + txtList[i2] + style[1];
    }
    return styledTxt;
  }
  var REGEXP_STRIPKEY, UTF_16LE_DECODER, UTF16, NUMFMT_UINT8, NUMFMT_UINT16, NUMFMT_UINT32, NUMFMT_UINT64, utils_default;
  var init_utils = __esm({
    "utils.ts"() {
      init_ripemd128();
      init_byte_utils();
      REGEXP_STRIPKEY = {
        mdx: /[().,\-&、 '/\\@_$\\!]()/g,
        // mdd:/[!”#$%&'()\\*\\+,-.\\/:;<=>\\?@\\[\\]\^_`{|}~]()/g,
        mdd: /([.][^.]*$)|[()., '/@]/g
      };
      UTF_16LE_DECODER = new TextDecoder("utf-16le");
      UTF16 = "UTF-16";
      NUMFMT_UINT8 = /* @__PURE__ */ Symbol("NUM_FMT_UINT8");
      NUMFMT_UINT16 = /* @__PURE__ */ Symbol("NUM_FMT_UINT16");
      NUMFMT_UINT32 = /* @__PURE__ */ Symbol("NUM_FMT_UINT32");
      NUMFMT_UINT64 = /* @__PURE__ */ Symbol("NUM_FMT_UINT64");
      utils_default = {
        getExtension,
        readUTF16,
        newUint8Array,
        levenshteinDistance,
        parseHeader,
        readNumber,
        b2n,
        mdxDecrypt,
        ripemd128,
        fast_decrypt,
        salsa_decrypt,
        appendBuffer,
        isTrue,
        wordCompare,
        substituteStylesheet,
        UTF16,
        REGEXP_STRIPKEY,
        NUMFMT_UINT8,
        NUMFMT_UINT16,
        NUMFMT_UINT32,
        NUMFMT_UINT64
      };
    }
  });

  // node_modules/fflate/esm/browser.js
  function unzlibSync(data, opts) {
    return inflt(data.subarray(zls(data, opts && opts.dictionary), -4), { i: 2 }, opts && opts.out, opts && opts.dictionary);
  }
  var u8, u16, i32, fleb, fdeb, clim, freb, _a, fl, revfl, _b, fd, revfd, rev, x, i, hMap, flt, i, i, i, i, fdt, i, flrm, fdrm, max, bits, bits16, shft, slc, ec, err, inflt, et, zls, td, tds;
  var init_browser = __esm({
    "node_modules/fflate/esm/browser.js"() {
      u8 = Uint8Array;
      u16 = Uint16Array;
      i32 = Int32Array;
      fleb = new u8([
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        1,
        1,
        1,
        1,
        2,
        2,
        2,
        2,
        3,
        3,
        3,
        3,
        4,
        4,
        4,
        4,
        5,
        5,
        5,
        5,
        0,
        /* unused */
        0,
        0,
        /* impossible */
        0
      ]);
      fdeb = new u8([
        0,
        0,
        0,
        0,
        1,
        1,
        2,
        2,
        3,
        3,
        4,
        4,
        5,
        5,
        6,
        6,
        7,
        7,
        8,
        8,
        9,
        9,
        10,
        10,
        11,
        11,
        12,
        12,
        13,
        13,
        /* unused */
        0,
        0
      ]);
      clim = new u8([16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]);
      freb = function(eb, start) {
        var b = new u16(31);
        for (var i2 = 0; i2 < 31; ++i2) {
          b[i2] = start += 1 << eb[i2 - 1];
        }
        var r = new i32(b[30]);
        for (var i2 = 1; i2 < 30; ++i2) {
          for (var j = b[i2]; j < b[i2 + 1]; ++j) {
            r[j] = j - b[i2] << 5 | i2;
          }
        }
        return { b, r };
      };
      _a = freb(fleb, 2);
      fl = _a.b;
      revfl = _a.r;
      fl[28] = 258, revfl[258] = 28;
      _b = freb(fdeb, 0);
      fd = _b.b;
      revfd = _b.r;
      rev = new u16(32768);
      for (i = 0; i < 32768; ++i) {
        x = (i & 43690) >> 1 | (i & 21845) << 1;
        x = (x & 52428) >> 2 | (x & 13107) << 2;
        x = (x & 61680) >> 4 | (x & 3855) << 4;
        rev[i] = ((x & 65280) >> 8 | (x & 255) << 8) >> 1;
      }
      hMap = (function(cd, mb, r) {
        var s = cd.length;
        var i2 = 0;
        var l = new u16(mb);
        for (; i2 < s; ++i2) {
          if (cd[i2])
            ++l[cd[i2] - 1];
        }
        var le = new u16(mb);
        for (i2 = 1; i2 < mb; ++i2) {
          le[i2] = le[i2 - 1] + l[i2 - 1] << 1;
        }
        var co;
        if (r) {
          co = new u16(1 << mb);
          var rvb = 15 - mb;
          for (i2 = 0; i2 < s; ++i2) {
            if (cd[i2]) {
              var sv = i2 << 4 | cd[i2];
              var r_1 = mb - cd[i2];
              var v = le[cd[i2] - 1]++ << r_1;
              for (var m = v | (1 << r_1) - 1; v <= m; ++v) {
                co[rev[v] >> rvb] = sv;
              }
            }
          }
        } else {
          co = new u16(s);
          for (i2 = 0; i2 < s; ++i2) {
            if (cd[i2]) {
              co[i2] = rev[le[cd[i2] - 1]++] >> 15 - cd[i2];
            }
          }
        }
        return co;
      });
      flt = new u8(288);
      for (i = 0; i < 144; ++i)
        flt[i] = 8;
      for (i = 144; i < 256; ++i)
        flt[i] = 9;
      for (i = 256; i < 280; ++i)
        flt[i] = 7;
      for (i = 280; i < 288; ++i)
        flt[i] = 8;
      fdt = new u8(32);
      for (i = 0; i < 32; ++i)
        fdt[i] = 5;
      flrm = /* @__PURE__ */ hMap(flt, 9, 1);
      fdrm = /* @__PURE__ */ hMap(fdt, 5, 1);
      max = function(a) {
        var m = a[0];
        for (var i2 = 1; i2 < a.length; ++i2) {
          if (a[i2] > m)
            m = a[i2];
        }
        return m;
      };
      bits = function(d, p, m) {
        var o = p / 8 | 0;
        return (d[o] | d[o + 1] << 8) >> (p & 7) & m;
      };
      bits16 = function(d, p) {
        var o = p / 8 | 0;
        return (d[o] | d[o + 1] << 8 | d[o + 2] << 16) >> (p & 7);
      };
      shft = function(p) {
        return (p + 7) / 8 | 0;
      };
      slc = function(v, s, e) {
        if (s == null || s < 0)
          s = 0;
        if (e == null || e > v.length)
          e = v.length;
        return new u8(v.subarray(s, e));
      };
      ec = [
        "unexpected EOF",
        "invalid block type",
        "invalid length/literal",
        "invalid distance",
        "stream finished",
        "no stream handler",
        ,
        // determined by compression function
        "no callback",
        "invalid UTF-8 data",
        "extra field too long",
        "date not in range 1980-2099",
        "filename too long",
        "stream finishing",
        "invalid zip data"
        // determined by unknown compression method
      ];
      err = function(ind, msg, nt) {
        var e = new Error(msg || ec[ind]);
        e.code = ind;
        if (Error.captureStackTrace)
          Error.captureStackTrace(e, err);
        if (!nt)
          throw e;
        return e;
      };
      inflt = function(dat, st, buf, dict) {
        var sl = dat.length, dl = dict ? dict.length : 0;
        if (!sl || st.f && !st.l)
          return buf || new u8(0);
        var noBuf = !buf;
        var resize = noBuf || st.i != 2;
        var noSt = st.i;
        if (noBuf)
          buf = new u8(sl * 3);
        var cbuf = function(l2) {
          var bl = buf.length;
          if (l2 > bl) {
            var nbuf = new u8(Math.max(bl * 2, l2));
            nbuf.set(buf);
            buf = nbuf;
          }
        };
        var final = st.f || 0, pos = st.p || 0, bt = st.b || 0, lm = st.l, dm = st.d, lbt = st.m, dbt = st.n;
        var tbts = sl * 8;
        do {
          if (!lm) {
            final = bits(dat, pos, 1);
            var type = bits(dat, pos + 1, 3);
            pos += 3;
            if (!type) {
              var s = shft(pos) + 4, l = dat[s - 4] | dat[s - 3] << 8, t = s + l;
              if (t > sl) {
                if (noSt)
                  err(0);
                break;
              }
              if (resize)
                cbuf(bt + l);
              buf.set(dat.subarray(s, t), bt);
              st.b = bt += l, st.p = pos = t * 8, st.f = final;
              continue;
            } else if (type == 1)
              lm = flrm, dm = fdrm, lbt = 9, dbt = 5;
            else if (type == 2) {
              var hLit = bits(dat, pos, 31) + 257, hcLen = bits(dat, pos + 10, 15) + 4;
              var tl = hLit + bits(dat, pos + 5, 31) + 1;
              pos += 14;
              var ldt = new u8(tl);
              var clt = new u8(19);
              for (var i2 = 0; i2 < hcLen; ++i2) {
                clt[clim[i2]] = bits(dat, pos + i2 * 3, 7);
              }
              pos += hcLen * 3;
              var clb = max(clt), clbmsk = (1 << clb) - 1;
              var clm = hMap(clt, clb, 1);
              for (var i2 = 0; i2 < tl; ) {
                var r = clm[bits(dat, pos, clbmsk)];
                pos += r & 15;
                var s = r >> 4;
                if (s < 16) {
                  ldt[i2++] = s;
                } else {
                  var c = 0, n = 0;
                  if (s == 16)
                    n = 3 + bits(dat, pos, 3), pos += 2, c = ldt[i2 - 1];
                  else if (s == 17)
                    n = 3 + bits(dat, pos, 7), pos += 3;
                  else if (s == 18)
                    n = 11 + bits(dat, pos, 127), pos += 7;
                  while (n--)
                    ldt[i2++] = c;
                }
              }
              var lt = ldt.subarray(0, hLit), dt = ldt.subarray(hLit);
              lbt = max(lt);
              dbt = max(dt);
              lm = hMap(lt, lbt, 1);
              dm = hMap(dt, dbt, 1);
            } else
              err(1);
            if (pos > tbts) {
              if (noSt)
                err(0);
              break;
            }
          }
          if (resize)
            cbuf(bt + 131072);
          var lms = (1 << lbt) - 1, dms = (1 << dbt) - 1;
          var lpos = pos;
          for (; ; lpos = pos) {
            var c = lm[bits16(dat, pos) & lms], sym = c >> 4;
            pos += c & 15;
            if (pos > tbts) {
              if (noSt)
                err(0);
              break;
            }
            if (!c)
              err(2);
            if (sym < 256)
              buf[bt++] = sym;
            else if (sym == 256) {
              lpos = pos, lm = null;
              break;
            } else {
              var add = sym - 254;
              if (sym > 264) {
                var i2 = sym - 257, b = fleb[i2];
                add = bits(dat, pos, (1 << b) - 1) + fl[i2];
                pos += b;
              }
              var d = dm[bits16(dat, pos) & dms], dsym = d >> 4;
              if (!d)
                err(3);
              pos += d & 15;
              var dt = fd[dsym];
              if (dsym > 3) {
                var b = fdeb[dsym];
                dt += bits16(dat, pos) & (1 << b) - 1, pos += b;
              }
              if (pos > tbts) {
                if (noSt)
                  err(0);
                break;
              }
              if (resize)
                cbuf(bt + 131072);
              var end = bt + add;
              if (bt < dt) {
                var shift = dl - dt, dend = Math.min(dt, end);
                if (shift + bt < 0)
                  err(3);
                for (; bt < dend; ++bt)
                  buf[bt] = dict[shift + bt];
              }
              for (; bt < end; ++bt)
                buf[bt] = buf[bt - dt];
            }
          }
          st.l = lm, st.p = lpos, st.b = bt, st.f = final;
          if (lm)
            final = 1, st.m = lbt, st.d = dm, st.n = dbt;
        } while (!final);
        return bt != buf.length && noBuf ? slc(buf, 0, bt) : buf.subarray(0, bt);
      };
      et = /* @__PURE__ */ new u8(0);
      zls = function(d, dict) {
        if ((d[0] & 15) != 8 || d[0] >> 4 > 7 || (d[0] << 8 | d[1]) % 31)
          err(6, "invalid zlib data");
        if ((d[1] >> 5 & 1) == +!dict)
          err(6, "invalid zlib data: " + (d[1] & 32 ? "need" : "unexpected") + " dictionary");
        return (d[1] >> 3 & 4) + 2;
      };
      td = typeof TextDecoder != "undefined" && /* @__PURE__ */ new TextDecoder();
      tds = 0;
      try {
        td.decode(et, { stream: true });
        tds = 1;
      } catch (e) {
      }
    }
  });

  // mdict-base.ts
  function loadFileScannerCtor() {
    if (_FileScanner) return _FileScanner;
    try {
      let cjsRequire = null;
      if (typeof __non_webpack_require__ === "function") {
        cjsRequire = __non_webpack_require__;
      } else {
        try {
          cjsRequire = eval('typeof require === "function" ? require : null');
        } catch {
          cjsRequire = null;
        }
      }
      if (cjsRequire) {
        _FileScanner = cjsRequire("./file-scanner.js").FileScanner;
        if (_FileScanner) return _FileScanner;
      }
    } catch {
    }
    throw new Error(
      'Constructing MDX/MDD with a file path requires a Node CJS context. In ESM or browser code, pass a Scanner explicitly: import { FileScanner } from "js-mdict/file-scanner"; new MDX(new FileScanner(path), path).'
    );
  }
  var _FileScanner, UTF_16LE_DECODER2, UTF162, UTF_8_DECODER, UTF8, BIG5_DECODER, BIG5, GB18030_DECODER, GB18030, MdictMeta, MDictBase, mdict_base_default;
  var init_mdict_base = __esm({
    "mdict-base.ts"() {
      init_lzo1x_wrapper();
      init_utils();
      init_byte_utils();
      init_browser();
      _FileScanner = null;
      UTF_16LE_DECODER2 = new TextDecoder("utf-16le");
      UTF162 = "UTF-16";
      UTF_8_DECODER = new TextDecoder("utf-8");
      UTF8 = "UTF-8";
      BIG5_DECODER = new TextDecoder("big5");
      BIG5 = "BIG5";
      GB18030_DECODER = new TextDecoder("gb18030");
      GB18030 = "GB18030";
      MdictMeta = class {
        fname = "";
        // mdx 密码
        passcode = "";
        // ext 文件后缀
        ext = "mdx";
        // mdx version
        version = 2;
        // num width
        numWidth = 4;
        // num format
        numFmt = utils_default.NUMFMT_UINT32;
        // encoding 编码
        encoding = "";
        // decoder 解码器
        decoder = new TextDecoder();
        // 是否加密
        encrypt = 0;
      };
      MDictBase = class {
        // 文件扫描
        scanner;
        // mdx meta
        meta = new MdictMeta();
        // options 读取选项
        options;
        // -------------------------
        // PART1: header
        // -------------------------
        // header start offset
        _headerStartOffset;
        // header end offset
        _headerEndOffset;
        // header 数据
        header;
        // ------------------------
        // PART2: keyHeader
        // ------------------------
        // keyHeader start offset
        _keyHeaderStartOffset;
        // keyHeader end offset
        _keyHeaderEndOffset;
        // keyHeader 数据
        keyHeader;
        // ------------------------
        // PART2: keyBlockInfo
        // ------------------------
        // keyBlockInfo start offset
        _keyBlockInfoStartOffset;
        // keyBlockInfo end offset
        _keyBlockInfoEndOffset;
        // keyBlockInfo 数据 (Key Block Info list)
        keyInfoList;
        // ------------------------
        // PART2: keyBlock
        // ------------------------
        // keyBlock start offset
        _keyBlockStartOffset;
        // keyBlock end offset
        _keyBlockEndOffset;
        // keyList 数据(词条列表)
        keywordList;
        // ------------------------
        // PART2: recordHeader
        // ------------------------
        // recordHeader start offset
        _recordHeaderStartOffset;
        // recordHeader end offset
        _recordHeaderEndOffset;
        // recordHeader 数据
        recordHeader;
        // ------------------------
        // PART2: recordBlockInfo
        // ------------------------
        // recordInfo start offset
        _recordInfoStartOffset;
        // recordInfo end offset
        _recordInfoEndOffset;
        // recordBlockInfo 数据
        recordInfoList;
        // ------------------------
        // PART2: recordBlock
        // ------------------------
        // recordBlock start offset
        _recordBlockStartOffset;
        // recordBlock end offset
        _recordBlockEndOffset;
        // keyData 数据
        recordBlockDataList;
        /**
         * mdict constructor
         *
         * Three input shapes are supported:
         *
         *  1. `new Mdict(path: string, options?)` — legacy API. Internally builds a
         *     Node {@link FileScanner} and reads the dictionary synchronously, so
         *     `lookup()` is sync. Requires CJS Node context.
         *  2. `new Mdict(scanner: SyncScanner, name: string, options?)` — explicit
         *     sync scanner (e.g. a custom in-memory implementation). Reads sync in
         *     the constructor; `lookup()` is sync.
         *  3. `new Mdict(scanner: AsyncScanner, name: string, options?)` — async
         *     scanner (e.g. {@link BlobScanner}). Constructor returns immediately;
         *     caller MUST `await mdict.init()` before any lookup, and lookups
         *     return Promises.
         *
         * The async path is the browser-friendly path. Use {@link MDX.create} /
         * {@link MDD.create} as a convenience factory that constructs +
         * `init()`s in one step.
         */
        constructor(input, nameOrPasscode, passcodeOrOptions, optionsOrUndefined) {
          let scanner;
          let name;
          let passcode;
          let options;
          if (typeof input === "string") {
            const FileScanner = loadFileScannerCtor();
            scanner = new FileScanner(input);
            name = input;
            passcode = typeof nameOrPasscode === "string" ? nameOrPasscode : void 0;
            options = passcodeOrOptions ?? (typeof nameOrPasscode === "object" ? nameOrPasscode : void 0);
          } else {
            scanner = input;
            name = nameOrPasscode ?? input.name ?? "unknown.mdx";
            passcode = typeof passcodeOrOptions === "string" ? passcodeOrOptions : void 0;
            options = optionsOrUndefined ?? (typeof passcodeOrOptions === "object" ? passcodeOrOptions : void 0);
          }
          this.meta.fname = name;
          this.meta.passcode = passcode;
          this.meta.ext = utils_default.getExtension(name, "mdx");
          this.scanner = scanner;
          this.options = options ?? {
            passcode,
            debug: false,
            resort: true,
            isStripKey: true,
            isCaseSensitive: false,
            encryptType: -1
          };
          if (passcode) {
          } else if (this.meta.version >= 3) {
          }
          this._headerStartOffset = 0;
          this._headerEndOffset = 0;
          this.header = {};
          this._keyHeaderStartOffset = 0;
          this._keyHeaderEndOffset = 0;
          this.keyHeader = {
            keywordBlocksNum: 0,
            keywordNum: 0,
            keyInfoUnpackSize: 0,
            keyInfoPackedSize: 0,
            keywordBlockPackedSize: 0
          };
          this._keyBlockInfoStartOffset = 0;
          this._keyBlockInfoEndOffset = 0;
          this.keyInfoList = [];
          this._keyBlockStartOffset = 0;
          this._keyBlockEndOffset = 0;
          this.keywordList = [];
          this._recordHeaderStartOffset = 0;
          this._recordHeaderEndOffset = 0;
          this.recordHeader = {
            recordBlocksNum: 0,
            entriesNum: 0,
            recordInfoCompSize: 0,
            recordBlockCompSize: 0
          };
          this._recordInfoStartOffset = 0;
          this._recordInfoEndOffset = 0;
          this.recordInfoList = [];
          this._recordBlockStartOffset = 0;
          this._recordBlockEndOffset = 0;
          this.recordBlockDataList = [];
          if (this.scanner.sync) {
            this.readDictSync();
            this._initialized = true;
          }
        }
        /** True once the dictionary has been read. */
        _initialized = false;
        /**
         * Initialize the dictionary by reading header, key info, and record info.
         *
         * Must be awaited before any lookup when constructed with an async
         * scanner. Idempotent: calling twice is a no-op. Calling on a sync-scanner
         * instance is also a no-op (the constructor already initialized it).
         */
        async init() {
          if (this._initialized) return;
          if (this.scanner.sync) {
            this.readDictSync();
          } else {
            await this.readDictAsync();
          }
          this._initialized = true;
        }
        strip(key) {
          const stripRe = utils_default.REGEXP_STRIPKEY[this.meta.ext];
          if (this._isStripKey() && stripRe) {
            key = key.replace(stripRe, "$1");
          }
          if (!this._isKeyCaseSensitive()) {
            key = key.toLowerCase();
          }
          if (this.meta.ext == "mdd" && stripRe) {
            key = key.replace(stripRe, "$1");
            key = key.replace(/_/g, "!");
          }
          return key.toLowerCase().trim();
        }
        comp(word1, word2) {
          return word1.localeCompare(word2);
        }
        // comp2(word1: string, word2: string): number {
        //   // if case-sensitive, the uppercase word is smaller than lowercase word
        //   // for example: `Holanda` is smaller than `abacaxi`
        //   // so when comparing with the words, we should use the dictionary order,
        //   // however, if we change the word to lowercase, the binary search algorithm will be confused
        //   // so, we use the enhanced compare function `common.wordCompare`
        //
        //   const key1 = this.strip(word1);
        //   const key2 = this.strip(word2);
        //
        //   const collator = new Intl.Collator('en-US');
        //   const result =  collator.compare(key1, key2);
        //   if (hasLatinies(word1) && hasLatinies(word2)){
        //     if (word1.length > word2.length) {
        //       return 1;
        //     } else if (word1.length < word2.length) {
        //       const result2 = word1.localeCompare(word2);
        //       if (result2 >= 0 ){
        //         return result2;
        //       } else {
        //         if (word1.length > word2.length) {
        //           return 1;
        //         }
        //         return -1;
        //       }
        //     }
        //   }
        //   if (hasLatinies(word1) || hasLatinies(word2)){
        //     if (word1.length > word2.length) {
        //       const result2 = word1.localeCompare(word2);
        //       if (result2 >= 0 ){
        //         return result2;
        //       } else {
        //         if (word1.length > word2.length) {
        //           return 1;
        //         }
        //         return -1;
        //       }
        //     } else if (word1.length < word2.length) {
        //       return 1;
        //     } else {
        //       if (hasLatinies(word1) && !hasLatinies(word2)){
        //         return 1;
        //       }
        //     }
        //   }
        //   if(result == 0) {
        //     // prefix
        //     if (word1.at(0) === '-' && word2.at(0) !== '-') {
        //       return 1;
        //     }
        //     if (word2.at(0) === '-' && word1.at(0) !== '-') {
        //       return 1;
        //     }
        //     //inner space and middle dash
        //     if (word2.indexOf('-') > 0 && word1.indexOf(' ') >0) {
        //       return 0;
        //     }
        //     if (word1.indexOf('-') > 0 && word2.indexOf(' ') >0) {
        //       return 0;
        //     }
        //
        //   }
        //   if (result < 0) {
        //     if (this.meta.ext == 'mdd') {
        //       if (key1.length > key2.length) {
        //         return this.strip(key1) > this.strip(key2) ? -1 : 1;
        //       } else if (key2.length > key1.length) {
        //         return 1;
        //       }
        //     }
        //     return result;
        //   }
        //   return result;
        // }
        _isKeyCaseSensitive() {
          return this.options.isCaseSensitive || utils_default.isTrue(this.header["isCaseSensitive"]);
        }
        _isStripKey() {
          return this.options.isStripKey || utils_default.isTrue(this.header["StripKey"]);
        }
        /** @deprecated use {@link init} (async) or {@link readDictSync} (sync). */
        async readDict() {
          if (this.scanner.sync) this.readDictSync();
          else await this.readDictAsync();
        }
        readDictSync() {
          this._readHeaderSync();
          this._readKeyHeaderSync();
          this._readKeyInfosSync();
          this._readKeyBlocksSync();
          this._readRecordHeaderSync();
          this._readRecordInfosSync();
          this.keywordList.sort((ki1, ki2) => ki1.keyText.localeCompare(ki2.keyText));
        }
        async readDictAsync() {
          await this._readHeader();
          await this._readKeyHeader();
          await this._readKeyInfos();
          if (!this.options.lazy) {
            await this._readKeyBlocks();
          }
          await this._readRecordHeader();
          await this._readRecordInfos();
          if (!this.options.lazy) {
            this.keywordList.sort((ki1, ki2) => {
              return ki1.keyText.localeCompare(ki2.keyText);
            });
          }
        }
        /**
         * STEP 4.2. split keys from key block
         * split key from key block buffer
         * @param {Buffer} keyBlock key block buffer
         * @param {number} keyBlockIdx
         */
        splitKeyBlock(keyBlock, keyBlockIdx) {
          const width = this.meta.encoding == "UTF-16" || this.meta.ext == "mdd" ? 2 : 1;
          const keyList = [];
          let keyStartIndex = 0;
          while (keyStartIndex < keyBlock.length) {
            let meaningOffset = 0;
            const meaningOffsetBuff = keyBlock.slice(keyStartIndex, keyStartIndex + this.meta.numWidth);
            meaningOffset = utils_default.b2n(meaningOffsetBuff);
            let keyEndIndex = -1;
            let i2 = keyStartIndex + this.meta.numWidth;
            while (i2 < keyBlock.length) {
              if (width === 1 && keyBlock[i2] == 0 || width === 2 && keyBlock[i2] == 0 && keyBlock[i2 + 1] == 0) {
                keyEndIndex = i2;
                break;
              }
              i2 += width;
            }
            if (keyEndIndex == -1) {
              break;
            }
            const keyTextBuffer = keyBlock.slice(keyStartIndex + this.meta.numWidth, keyEndIndex);
            const keyText = this.meta.decoder.decode(keyTextBuffer);
            if (keyList.length > 0) {
              keyList[keyList.length - 1].recordEndOffset = meaningOffset;
            }
            keyList.push({
              recordStartOffset: meaningOffset,
              keyText,
              keyBlockIdx,
              recordEndOffset: -1
            });
            keyStartIndex = keyEndIndex + width;
          }
          return keyList;
        }
        /**
         * STEP 1. read dictionary header
         * Get mdx header info (xml content to object)
         * [0:4], 4 bytes header length (header_byte_size), big-endian, 4 bytes, 16 bits
         * [4:header_byte_size + 4] header_bytes
         * [header_bytes_size + 4:header_bytes_size +8] adler32 checksum
         * should be:
         * assert(zlib.adler32(header_bytes) & 0xffffffff, adler32)
         *
         */
        /**
         * Synchronously read `length` bytes at `offset`. Throws if the underlying
         * scanner is async — only valid on sync scanners (e.g. {@link FileScanner}).
         */
        _readBufferSync(offset, length) {
          const r = this.scanner.readBuffer(offset, length);
          if (r instanceof Promise) {
            throw new Error("Async scanner cannot be read synchronously. Call init() and await it instead.");
          }
          return r;
        }
        async _readHeader() {
          const headerByteSizeBuff = await this.scanner.readBuffer(0, 4);
          const headerByteSize = utils_default.b2n(headerByteSizeBuff);
          const headerBuffer = await this.scanner.readBuffer(4, headerByteSize);
          this._processHeader(headerByteSize, headerBuffer);
        }
        _readHeaderSync() {
          const headerByteSizeBuff = this._readBufferSync(0, 4);
          const headerByteSize = utils_default.b2n(headerByteSizeBuff);
          const headerBuffer = this._readBufferSync(4, headerByteSize);
          this._processHeader(headerByteSize, headerBuffer);
        }
        _processHeader(headerByteSize, headerBuffer) {
          this._headerEndOffset = headerByteSize + 4 + 4;
          this._keyHeaderStartOffset = headerByteSize + 4 + 4;
          const headerText = UTF_16LE_DECODER2.decode(headerBuffer);
          Object.assign(this.header, utils_default.parseHeader(headerText));
          this.header["KeyCaseSensitive"] = this.header["KeyCaseSensitive"] || "No";
          this.header["StripKey"] = this.header["StripKey"] || "Yes";
          if (!this.header["Encrypted"] || this.header["Encrypted"] == "" || this.header["Encrypted"] == "No") {
            this.meta.encrypt = 0;
          } else if (this.header["Encrypted"] == "Yes") {
            this.meta.encrypt = 1;
          } else {
            this.meta.encrypt = parseInt(this.header["Encrypted"], 10);
          }
          if (this.options.encryptType && this.options.encryptType != -1) {
            this.meta.encrypt = this.options.encryptType;
          }
          this.meta.version = parseFloat(this.header["GeneratedByEngineVersion"]);
          if (this.meta.version >= 2) {
            this.meta.numWidth = 8;
            this.meta.numFmt = utils_default.NUMFMT_UINT64;
          } else {
            this.meta.numWidth = 4;
            this.meta.numFmt = utils_default.NUMFMT_UINT32;
          }
          if (!this.header["Encoding"] || this.header["Encoding"] == "") {
            this.meta.encoding = UTF8;
            this.meta.decoder = UTF_8_DECODER;
          } else if (this.header["Encoding"] == "GBK" || this.header["Encoding"] == "GB2312") {
            this.meta.encoding = GB18030;
            this.meta.decoder = GB18030_DECODER;
          } else if (this.header["Encoding"].toLowerCase() == "big5") {
            this.meta.encoding = BIG5;
            this.meta.decoder = BIG5_DECODER;
          } else {
            this.meta.encoding = this.header["Encoding"].toLowerCase() == "utf16" || this.header["Encoding"].toLowerCase() == "utf-16" ? UTF162 : UTF8;
            if (this.meta.encoding == UTF162) {
              this.meta.decoder = UTF_16LE_DECODER2;
            } else {
              this.meta.decoder = UTF_8_DECODER;
            }
          }
          if (this.meta.ext === "mdd") {
            this.meta.encoding = UTF162;
            this.meta.decoder = UTF_16LE_DECODER2;
          }
        }
        /**
         * STEP 2. read key block header
         * read key block header
         */
        async _readKeyHeader() {
          this._keyHeaderStartOffset = this._headerEndOffset;
          const headerMetaSize = this.meta.version >= 2 ? 8 * 5 : 4 * 4;
          const keyHeaderBuff = await this.scanner.readBuffer(this._keyHeaderStartOffset, headerMetaSize);
          this._processKeyHeader(keyHeaderBuff, headerMetaSize);
        }
        _readKeyHeaderSync() {
          this._keyHeaderStartOffset = this._headerEndOffset;
          const headerMetaSize = this.meta.version >= 2 ? 8 * 5 : 4 * 4;
          const keyHeaderBuff = this._readBufferSync(this._keyHeaderStartOffset, headerMetaSize);
          this._processKeyHeader(keyHeaderBuff, headerMetaSize);
        }
        /**
         * STEP 2 (parse). header info struct:
         * [0:8]/[0:4]   - number of key blocks
         * [8:16]/[4:8]  - number of entries
         * [16:24]/[8:12] - key block info decompressed size (if version >= 2.0, else not exist)
         * [24:32]/null - key block info size
         * [32:40]/[12:16] - key block size
         * note: if version <2.0, the key info buffer size is 4 * 4, otherwise 5 * 8.
         */
        _processKeyHeader(keyHeaderBuff, headerMetaSize) {
          if (this.meta.encrypt & 1) {
            if (!this.meta.passcode || this.meta.passcode == "") {
              throw Error(" user identification is needed to read encrypted file");
            }
            if (this.header["RegisterBy"] == "Email") {
              throw Error("encrypted file not support yet");
            } else {
              throw Error("encrypted file not support yet");
            }
          }
          let offset = 0;
          const keywordBlockNumBuff = keyHeaderBuff.slice(offset, offset + this.meta.numWidth);
          this.keyHeader.keywordBlocksNum = utils_default.b2n(keywordBlockNumBuff);
          offset += this.meta.numWidth;
          const keywordNumBuff = keyHeaderBuff.slice(offset, offset + this.meta.numWidth);
          this.keyHeader.keywordNum = utils_default.b2n(keywordNumBuff);
          offset += this.meta.numWidth;
          if (this.meta.version >= 2) {
            const keyInfoUnpackSizeBuff = keyHeaderBuff.slice(offset, offset + this.meta.numWidth);
            const keyInfoUnpackSize = utils_default.b2n(keyInfoUnpackSizeBuff);
            offset += this.meta.numWidth;
            this.keyHeader.keyInfoUnpackSize = keyInfoUnpackSize;
          }
          const keyInfoPackedSizeBuff = keyHeaderBuff.slice(offset, offset + this.meta.numWidth);
          const keyInfoPackedSize = utils_default.b2n(keyInfoPackedSizeBuff);
          offset += this.meta.numWidth;
          this.keyHeader.keyInfoPackedSize = keyInfoPackedSize;
          const keywordBlockPackedSizeBuff = keyHeaderBuff.slice(offset, offset + this.meta.numWidth);
          const keywordBlockPackedSize = utils_default.b2n(keywordBlockPackedSizeBuff);
          offset += this.meta.numWidth;
          this.keyHeader.keywordBlockPackedSize = keywordBlockPackedSize;
          this._keyHeaderEndOffset = this._keyHeaderStartOffset + headerMetaSize + (this.meta.version >= 2 ? 4 : 0);
        }
        /**
         * STEP 3. read key block info, if you want quick search, read at here already enough
         * read key block info
         * key block info list
         */
        async _readKeyInfos() {
          this._keyBlockInfoStartOffset = this._keyHeaderEndOffset;
          const buf = await this.scanner.readBuffer(this._keyBlockInfoStartOffset, this.keyHeader.keyInfoPackedSize);
          this._processKeyInfos(buf);
        }
        _readKeyInfosSync() {
          this._keyBlockInfoStartOffset = this._keyHeaderEndOffset;
          const buf = this._readBufferSync(this._keyBlockInfoStartOffset, this.keyHeader.keyInfoPackedSize);
          this._processKeyInfos(buf);
        }
        _processKeyInfos(keyBlockInfoBuff) {
          const keyBlockInfoList = this._decodeKeyInfo(keyBlockInfoBuff);
          this._keyBlockInfoEndOffset = this._keyBlockInfoStartOffset + this.keyHeader.keyInfoPackedSize;
          assert(
            this.keyHeader.keywordBlocksNum === keyBlockInfoList.length,
            "the num_key_info_list should equals to key_block_info_list"
          );
          this.keyInfoList = keyBlockInfoList;
          this._keyBlockStartOffset = this._keyBlockInfoEndOffset;
          this._keyBlockEndOffset = this._keyBlockStartOffset + this.keyHeader.keywordBlockPackedSize;
          this._recordBlockStartOffset = this._keyBlockInfoEndOffset + this.keyHeader.keywordBlockPackedSize;
        }
        /**
         * STEP 3.1. decode key block info, this function will invokde in `_readKeyBlockInfo`
         * and decode the first key and last key infomation, etc.
         * @param {Uint8Array} keyInfoBuff key block info buffer
         */
        _decodeKeyInfo(keyInfoBuff) {
          const keyBlockNum = this.keyHeader.keywordBlocksNum;
          if (this.meta.version == 2) {
            const packType = keyInfoBuff.subarray(0, 4).join("");
            if (this.meta.encrypt === 2) {
              keyInfoBuff = utils_default.mdxDecrypt(keyInfoBuff);
            }
            assert(
              this.keyHeader.keyInfoPackedSize == keyInfoBuff.length,
              `key_block_info keyInfoPackedSize ${this.keyHeader.keyInfoPackedSize} should equal to key-info buffer length ${keyInfoBuff.length}`
            );
            if (this.meta.version >= 2 && packType == "2000") {
              const keyInfoBuffUnpacked = unzlibSync(keyInfoBuff.slice(8));
              assert(
                this.keyHeader.keyInfoUnpackSize == keyInfoBuffUnpacked.length,
                `key_block_info keyInfoUnpackSize  ${this.keyHeader.keyInfoUnpackSize} should equal to keyInfoBuffUnpacked buffer length ${keyInfoBuffUnpacked.length}`
              );
              keyInfoBuff = keyInfoBuffUnpacked;
            }
          }
          const keyBlockInfoList = [];
          let entriesCount = 0;
          let kbCount = 0;
          let indexOffset = 0;
          let kbPackSizeAccu = 0;
          let kbUnpackSizeAccu = 0;
          while (kbCount < keyBlockNum) {
            let blockWordCount = 0;
            let packSize = 0;
            let unpackSize = 0;
            let firstWordSize = 0;
            let lastWordSize = 0;
            let firstKey = "";
            let lastKey = "";
            blockWordCount = utils_default.b2n(keyInfoBuff.slice(indexOffset, indexOffset + this.meta.numWidth));
            indexOffset += this.meta.numWidth;
            firstWordSize = utils_default.b2n(keyInfoBuff.slice(indexOffset, indexOffset + this.meta.numWidth / 4));
            indexOffset += this.meta.numWidth / 4;
            if (this.meta.version >= 2) {
              if (this.meta.encoding === UTF162) {
                firstWordSize = (firstWordSize + 1) * 2;
              } else {
                firstWordSize += 1;
              }
            } else {
              if (this.meta.encoding === UTF162) {
                firstWordSize = firstWordSize * 2;
              }
            }
            const firstWordBuffer = keyInfoBuff.slice(indexOffset, indexOffset + firstWordSize);
            indexOffset += firstWordSize;
            lastWordSize = utils_default.b2n(keyInfoBuff.slice(indexOffset, indexOffset + this.meta.numWidth / 4));
            indexOffset += this.meta.numWidth / 4;
            if (this.meta.version >= 2) {
              if (this.meta.encoding === UTF162) {
                lastWordSize = (lastWordSize + 1) * 2;
              } else {
                lastWordSize += 1;
              }
            } else {
              if (this.meta.encoding === UTF162) {
                lastWordSize = lastWordSize * 2;
              }
            }
            const lastWordBuffer = keyInfoBuff.slice(indexOffset, indexOffset + lastWordSize);
            indexOffset += lastWordSize;
            packSize = utils_default.b2n(keyInfoBuff.slice(indexOffset, indexOffset + this.meta.numWidth));
            indexOffset += this.meta.numWidth;
            unpackSize = utils_default.b2n(keyInfoBuff.slice(indexOffset, indexOffset + this.meta.numWidth));
            indexOffset += this.meta.numWidth;
            if (this.meta.encoding === UTF162) {
              firstKey = this.meta.decoder.decode(firstWordBuffer);
              lastKey = this.meta.decoder.decode(lastWordBuffer);
            } else {
              firstKey = this.meta.decoder.decode(firstWordBuffer);
              lastKey = this.meta.decoder.decode(lastWordBuffer);
            }
            keyBlockInfoList.push({
              firstKey,
              lastKey,
              keyBlockPackSize: packSize,
              keyBlockPackAccumulator: kbPackSizeAccu,
              keyBlockUnpackSize: unpackSize,
              keyBlockUnpackAccumulator: kbUnpackSizeAccu,
              keyBlockEntriesNum: blockWordCount,
              keyBlockEntriesNumAccumulator: entriesCount,
              keyBlockInfoIndex: kbCount
            });
            kbCount += 1;
            entriesCount += blockWordCount;
            kbPackSizeAccu += packSize;
            kbUnpackSizeAccu += unpackSize;
          }
          assert(kbPackSizeAccu === this.keyHeader.keywordBlockPackedSize);
          return keyBlockInfoList;
        }
        /**
         * step 4.1. decode key block
         * find the key block by the phrase
         * @param kbPackedBuff
         * @param unpackSize
         */
        unpackKeyBlock(kbPackedBuff, unpackSize) {
          const compTypeHex = bytesToHex(kbPackedBuff, 4);
          let keyBlock;
          if (compTypeHex == "00000000") {
            keyBlock = kbPackedBuff.slice(8);
          } else if (compTypeHex == "01000000") {
            keyBlock = lzo1x_wrapper_default.decompress(kbPackedBuff.slice(8), unpackSize, 0);
          } else if (compTypeHex === "02000000") {
            keyBlock = unzlibSync(kbPackedBuff.slice(8));
          } else {
            throw Error(`cannot determine the compress type: ${compTypeHex}`);
          }
          return keyBlock;
        }
        /**
         * STEP 4. decode key block
         * decode key block return the total keys list,
         * Note: this method runs very slow, please do not use this unless special target
         */
        async _readKeyBlocks() {
          this._keyBlockStartOffset = this._keyBlockInfoEndOffset;
          const blocks = [];
          for (const info of this.keyInfoList) {
            const start = this._keyBlockStartOffset + info.keyBlockPackAccumulator;
            blocks.push(await this.scanner.readBuffer(start, info.keyBlockPackSize));
          }
          this._processKeyBlocks(blocks);
        }
        _readKeyBlocksSync() {
          this._keyBlockStartOffset = this._keyBlockInfoEndOffset;
          const blocks = [];
          for (const info of this.keyInfoList) {
            const start = this._keyBlockStartOffset + info.keyBlockPackAccumulator;
            blocks.push(this._readBufferSync(start, info.keyBlockPackSize));
          }
          this._processKeyBlocks(blocks);
        }
        _processKeyBlocks(blocks) {
          let keyBlockList = [];
          for (let idx = 0; idx < this.keyInfoList.length; idx++) {
            const unpackSize = this.keyInfoList[idx].keyBlockUnpackSize;
            const keyBlock = this.unpackKeyBlock(blocks[idx], unpackSize);
            const splitKeyBlock = this.splitKeyBlock(keyBlock, idx);
            if (keyBlockList.length > 0 && keyBlockList[keyBlockList.length - 1].recordEndOffset == -1) {
              keyBlockList[keyBlockList.length - 1].recordEndOffset = splitKeyBlock[0].recordStartOffset;
            }
            keyBlockList = keyBlockList.concat(splitKeyBlock);
          }
          if (keyBlockList[keyBlockList.length - 1].recordEndOffset === -1) {
            keyBlockList[keyBlockList.length - 1].recordEndOffset = -1;
          }
          assert(
            keyBlockList.length === this.keyHeader.keywordNum,
            `key list length: ${keyBlockList.length} should equal to key entries num: ${this.keyHeader.keywordNum}`
          );
          this._keyBlockEndOffset = this._keyBlockStartOffset + this.keyHeader.keywordBlockPackedSize;
          this.keywordList = keyBlockList;
        }
        /**
         * STEP 5.
         * decode record header,
         * includes:
         * [0:8/4]    - record block number
         * [8:16/4:8] - num entries the key-value entries number
         * [16:24/8:12] - record block info size
         * [24:32/12:16] - record block size
         */
        async _readRecordHeader() {
          this._recordHeaderStartOffset = this._keyBlockInfoEndOffset + this.keyHeader.keywordBlockPackedSize;
          const recordHeaderLen = this.meta.version >= 2 ? 4 * 8 : 4 * 4;
          this._recordHeaderEndOffset = this._recordHeaderStartOffset + recordHeaderLen;
          const recordHeaderBuffer = await this.scanner.readBuffer(this._recordHeaderStartOffset, recordHeaderLen);
          this._processRecordHeader(recordHeaderBuffer);
        }
        _readRecordHeaderSync() {
          this._recordHeaderStartOffset = this._keyBlockInfoEndOffset + this.keyHeader.keywordBlockPackedSize;
          const recordHeaderLen = this.meta.version >= 2 ? 4 * 8 : 4 * 4;
          this._recordHeaderEndOffset = this._recordHeaderStartOffset + recordHeaderLen;
          const recordHeaderBuffer = this._readBufferSync(this._recordHeaderStartOffset, recordHeaderLen);
          this._processRecordHeader(recordHeaderBuffer);
        }
        _processRecordHeader(recordHeaderBuffer) {
          let ofset = 0;
          const recordBlocksNum = utils_default.b2n(recordHeaderBuffer.slice(ofset, ofset + this.meta.numWidth));
          ofset += this.meta.numWidth;
          const entriesNum = utils_default.b2n(recordHeaderBuffer.slice(ofset, ofset + this.meta.numWidth));
          assert(entriesNum === this.keyHeader.keywordNum);
          ofset += this.meta.numWidth;
          const recordInfoCompSize = utils_default.b2n(recordHeaderBuffer.slice(ofset, ofset + this.meta.numWidth));
          ofset += this.meta.numWidth;
          const recordBlockCompSize = utils_default.b2n(recordHeaderBuffer.slice(ofset, ofset + this.meta.numWidth));
          this.recordHeader = {
            recordBlocksNum,
            entriesNum,
            recordInfoCompSize,
            recordBlockCompSize
          };
        }
        /**
         * STEP 6.
         * decode record Info,
         */
        async _readRecordInfos() {
          this._recordInfoStartOffset = this._recordHeaderEndOffset;
          const buf = await this.scanner.readBuffer(this._recordInfoStartOffset, this.recordHeader.recordInfoCompSize);
          this._processRecordInfos(buf);
        }
        _readRecordInfosSync() {
          this._recordInfoStartOffset = this._recordHeaderEndOffset;
          const buf = this._readBufferSync(this._recordInfoStartOffset, this.recordHeader.recordInfoCompSize);
          this._processRecordInfos(buf);
        }
        /**
         * STEP 6 (parse). record_block_info_list entries each have:
         *   { packSize, packAccumulateOffset, unpackSize, unpackAccumulatorOffset }
         * Every record block will contain many key entries.
         */
        _processRecordInfos(recordInfoBuff) {
          const recordInfoList = [];
          let offset = 0;
          let compressedAdder = 0;
          let decompressionAdder = 0;
          for (let i2 = 0; i2 < this.recordHeader.recordBlocksNum; i2++) {
            const packSize = utils_default.b2n(recordInfoBuff.slice(offset, offset + this.meta.numWidth));
            offset += this.meta.numWidth;
            const unpackSize = utils_default.b2n(recordInfoBuff.slice(offset, offset + this.meta.numWidth));
            offset += this.meta.numWidth;
            recordInfoList.push({
              packSize,
              packAccumulateOffset: compressedAdder,
              unpackSize,
              unpackAccumulatorOffset: decompressionAdder
            });
            compressedAdder += packSize;
            decompressionAdder += unpackSize;
          }
          assert(offset === this.recordHeader.recordInfoCompSize);
          assert(compressedAdder === this.recordHeader.recordBlockCompSize);
          this.recordInfoList = recordInfoList;
          if (this.keywordList.length > 0) {
            const lastRec = this.recordInfoList[this.recordInfoList.length - 1];
            this.keywordList[this.keywordList.length - 1].recordEndOffset = lastRec.unpackAccumulatorOffset + lastRec.unpackSize;
          }
          this._recordInfoEndOffset = this._recordInfoStartOffset + this.recordHeader.recordInfoCompSize;
          this._recordBlockStartOffset = this._recordInfoEndOffset;
        }
        /**
         * STEP 7.
         * read all records block,
         * this is a slow method, do not use!
         */
        async _readRecordBlocks() {
          this._recordBlockStartOffset = this._recordInfoEndOffset;
          const keyData = [];
          let sizeCounter = 0;
          let itemCounter = 0;
          let recordOffset = this._recordBlockStartOffset;
          for (let idx = 0; idx < this.recordInfoList.length; idx++) {
            let compressType = "none";
            const recordInfo = this.recordInfoList[idx];
            const packSize = recordInfo.packSize;
            const unpackSize = recordInfo.unpackSize;
            const rbPackBuff = await this.scanner.readBuffer(recordOffset, packSize);
            recordOffset += packSize;
            const rbCompTypeHex = bytesToHex(rbPackBuff, 4);
            let recordBlock = new Uint8Array(rbPackBuff.length);
            if (rbCompTypeHex === "00000000") {
              recordBlock = rbPackBuff.slice(8, rbPackBuff.length);
            } else {
              let blockBufDecrypted = null;
              if (this.meta.encrypt === 1) {
                blockBufDecrypted = utils_default.mdxDecrypt(rbPackBuff);
              } else {
                blockBufDecrypted = rbPackBuff.slice(8, rbPackBuff.length);
              }
              if (rbCompTypeHex === "01000000") {
                compressType = "lzo";
                recordBlock = lzo1x_wrapper_default.decompress(blockBufDecrypted, unpackSize, 0);
              } else if (rbCompTypeHex === "02000000") {
                compressType = "zlib";
                recordBlock = unzlibSync(blockBufDecrypted);
              }
            }
            assert(recordBlock.length === unpackSize);
            let offset = 0;
            let i2 = 0;
            while (i2 < this.keywordList.length) {
              const cur = this.keywordList[i2];
              const recordStart = cur.recordStartOffset;
              const keyText = cur.keyText;
              if (recordStart - offset >= recordBlock.length) {
                break;
              }
              let recordEnd;
              if (i2 < this.keywordList.length - 1) {
                recordEnd = this.keywordList[i2 + 1].recordStartOffset;
              } else {
                recordEnd = recordBlock.length + offset;
              }
              i2 += 1;
              keyData.push({
                key: keyText,
                idx: itemCounter,
                // data,
                encoding: this.meta.encoding,
                // record_start,
                // record_end,
                record_idx: idx,
                record_comp_start: recordOffset,
                record_compressed_size: packSize,
                record_decompressed_size: unpackSize,
                record_comp_type: compressType,
                record_encrypted: this.meta.encrypt === 1,
                relative_record_start: recordStart - offset,
                relative_record_end: recordEnd - offset
              });
              itemCounter++;
            }
            offset += recordBlock.length;
            sizeCounter += packSize;
          }
          assert(sizeCounter === this.recordHeader.recordBlockCompSize);
          this.recordBlockDataList = keyData;
          this._recordBlockEndOffset = this._recordBlockStartOffset + sizeCounter;
        }
        /**
         * read a fixed width number
         * @param data
         * @param isLittleEndian
         * @param numfmt
         * @private
         */
        // private _readNumber(data: Uint8Array): number {
        //   const dataView = new DataView(data.buffer);
        //   let numfmt = common.NUMFMT_UINT16;
        //   switch (data.length) {
        //     case 1:
        //       numfmt = common.NUMFMT_UINT8;
        //       break;
        //     case 2:
        //       numfmt = common.NUMFMT_UINT16;
        //       break;
        //     case 3:
        //       numfmt = common.NUMFMT_UINT32;
        //       break;
        //     case 4:
        //       numfmt = common.NUMFMT_UINT64;
        //       break;
        //   }
        //
        //   if (numfmt == null) {
        //     numfmt = this.meta.numFmt;
        //   }
        //
        //   if (numfmt == common.NUMFMT_UINT16) {
        //     // return dataView.getUint16(0, isLittleEndian);
        //     return common.readNumber(Buffer.from(data), common.NUMFMT_UINT16 as NumFmt);
        //   } else if (numfmt == common.NUMFMT_UINT32) {
        //     return common.readNumber(Buffer.from(data), common.NUMFMT_UINT32 as NumFmt);
        //     // return dataView.getUint32(0, isLittleEndian);
        //   } else if (numfmt == common.NUMFMT_UINT64) {
        //     try{
        //       return common.readNumber(Buffer.from(data), common.NUMFMT_UINT64 as NumFmt);
        //
        //     } catch {
        //       return 2**53;
        //     }
        //     // return dataView.getBigUint64(0, isLittleEndian) as bigint;
        //   } else {
        //     return dataView.getUint8(0);
        //   }
        // }
      };
      mdict_base_default = MDictBase;
    }
  });

  // mdict.ts
  var Mdict;
  var init_mdict = __esm({
    "mdict.ts"() {
      init_mdict_base();
      init_utils();
      init_lzo1x_wrapper();
      init_browser();
      init_byte_utils();
      Mdict = class extends mdict_base_default {
        /**
         * Construct an Mdict.
         *
         *  - `new Mdict(path, options?)`              — legacy API (Node only).
         *  - `new Mdict(scanner, name, options?)`     — explicit scanner.
         *
         * When the scanner is sync (or a path is given, which builds a sync
         * FileScanner internally), reading happens in the constructor. When the
         * scanner is async (e.g. {@link BlobScanner}), call `await mdict.init()`
         * before any lookup.
         */
        constructor(input, nameOrOptions, optionsArg) {
          let name;
          let options;
          if (typeof input === "string") {
            name = input;
            options = (typeof nameOrOptions === "object" ? nameOrOptions : optionsArg) ?? {};
          } else {
            name = typeof nameOrOptions === "string" ? nameOrOptions : input.name ?? "unknown.mdx";
            options = optionsArg ?? (typeof nameOrOptions === "object" ? nameOrOptions : {});
          }
          options = {
            passcode: options.passcode ?? "",
            debug: options.debug ?? false,
            resort: options.resort ?? true,
            isStripKey: options.isStripKey ?? true,
            isCaseSensitive: options.isCaseSensitive ?? true,
            encryptType: options.encryptType ?? -1,
            lazy: options.lazy ?? false
          };
          const passcode = options.passcode || void 0;
          super(input, name, passcode, options);
        }
        /**
         * lookupKeyInfoItem lookup the `keyInfoItem`
         * the `keyInfoItem` contains key-word record block location: recordStartOffset
         * the `recordStartOffset` should indicate the unpacked record data relative offset
         * @param word the target word phrase
         */
        lookupKeyBlockByWord(word, isAssociate = false) {
          const list = this.keywordList;
          let left = 0;
          let right = list.length - 1;
          let mid = 0;
          while (left <= right) {
            mid = left + (right - left >> 1);
            const compRes = this.comp(word, list[mid].keyText);
            if (compRes > 0) {
              left = mid + 1;
            } else if (compRes == 0) {
              break;
            } else {
              right = mid - 1;
            }
          }
          if (!list[mid] || this.comp(word, list[mid].keyText) != 0) {
            if (!isAssociate) {
              return void 0;
            }
          }
          return list[mid];
        }
        lookupRecordByKeyBlock(item) {
          const recordBlockIndex = this.reduceRecordBlockInfo(item.recordStartOffset);
          const recordBlockInfo = this.recordInfoList[recordBlockIndex];
          if (!recordBlockInfo) {
            throw new Error(`recordBlockInfo[${recordBlockIndex}] is missing`);
          }
          const offset = this._recordBlockStartOffset + recordBlockInfo.packAccumulateOffset;
          const start = item.recordStartOffset - recordBlockInfo.unpackAccumulatorOffset;
          const end = item.recordEndOffset - recordBlockInfo.unpackAccumulatorOffset;
          const finish = (recordBuffer) => {
            const unpacked = this.decompressBuff(recordBuffer, recordBlockInfo.unpackSize);
            return unpacked.slice(start, end);
          };
          const buf = this.scanner.readBuffer(offset, recordBlockInfo.packSize);
          return buf instanceof Promise ? buf.then(finish) : finish(buf);
        }
        lookupPartialKeyBlockListByKeyInfoId(keyInfoId) {
          const keyInfo = this.keyInfoList[keyInfoId];
          if (!keyInfo) {
            throw new Error(`keyInfoList[${keyInfoId}] is missing`);
          }
          const packSize = keyInfo.keyBlockPackSize;
          const unpackSize = keyInfo.keyBlockUnpackSize;
          const startOffset = keyInfo.keyBlockPackAccumulator + this._keyBlockStartOffset;
          const finish = (keyBlockPackedBuff) => {
            const keyBlock = this.unpackKeyBlock(keyBlockPackedBuff, unpackSize);
            return this.splitKeyBlock(keyBlock, keyInfoId);
          };
          const buf = this.scanner.readBuffer(startOffset, packSize);
          return buf instanceof Promise ? buf.then(finish) : finish(buf);
        }
        /**
         * lookupInfoBlock reduce word find the nearest key block
         * @param {string} word searching phrase
         * @param keyInfoList
         */
        lookupKeyInfoByWord(word, keyInfoList) {
          const list = keyInfoList ? keyInfoList : this.keyInfoList;
          let left = 0;
          let right = list.length - 1;
          let mid = 0;
          while (left <= right) {
            mid = left + (right - left >> 1);
            const item = list[mid];
            if (this.comp(word, item.firstKey) >= 0 && this.comp(word, item.lastKey) <= 0) {
              return mid;
            } else if (this.comp(word, item.lastKey) >= 0) {
              left = mid + 1;
            } else {
              right = mid - 1;
            }
          }
          return -1;
        }
        decompressBuff(recordBuffer, unpackSize) {
          const rbCompTypeHex = bytesToHex(recordBuffer, 4);
          let unpackRecordBlockBuff = new Uint8Array(recordBuffer.length);
          if (rbCompTypeHex === "00000000") {
            unpackRecordBlockBuff = recordBuffer.slice(8);
          } else {
            let blockBufDecrypted = null;
            if (this.meta.encrypt === 1) {
              blockBufDecrypted = utils_default.mdxDecrypt(recordBuffer);
            } else {
              blockBufDecrypted = recordBuffer.subarray(8, recordBuffer.length);
            }
            if (rbCompTypeHex === "01000000") {
              unpackRecordBlockBuff = lzo1x_wrapper_default.decompress(blockBufDecrypted, unpackSize, 1308672);
            } else if (rbCompTypeHex === "02000000") {
              unpackRecordBlockBuff = unzlibSync(blockBufDecrypted);
            }
          }
          return unpackRecordBlockBuff;
        }
        /**
         * find record which record start locate
         * @param {number} recordStart record start offset
         */
        reduceRecordBlockInfo(recordStart) {
          let left = 0;
          let right = this.recordInfoList.length - 1;
          let mid = 0;
          while (left <= right) {
            mid = left + (right - left >> 1);
            if (recordStart >= this.recordInfoList[mid].unpackAccumulatorOffset) {
              left = mid + 1;
            } else {
              right = mid - 1;
            }
          }
          return left - 1;
        }
        close() {
          this.scanner.close();
          this.keywordList = [];
          this.keyInfoList = [];
          this.recordInfoList = [];
        }
      };
    }
  });

  // scanner.ts
  var BlobScanner;
  var init_scanner = __esm({
    "scanner.ts"() {
      BlobScanner = class {
        sync = false;
        blob;
        constructor(blob) {
          this.blob = blob;
        }
        async readBuffer(offset, length) {
          const start = typeof offset === "bigint" ? Number(offset) : offset;
          const end = start + length;
          const slice = this.blob.slice(start, end);
          const buffer = await slice.arrayBuffer();
          return new Uint8Array(buffer);
        }
        async readNumber(offset, length) {
          const slice = this.blob.slice(offset, offset + length);
          const buffer = await slice.arrayBuffer();
          return new DataView(buffer);
        }
        close() {
        }
      };
    }
  });

  // mdx.ts
  var MDX;
  var init_mdx = __esm({
    "mdx.ts"() {
      init_mdict();
      init_scanner();
      init_utils();
      MDX = class _MDX extends Mdict {
        // Reuse Mdict's flexible constructor: accepts either a path string (legacy
        // sync API, Node only) or a Scanner + name (the new async-friendly API).
        constructor(input, nameOrOptions, optionsArg) {
          super(input, nameOrOptions, optionsArg);
        }
        /**
         * Create and initialize an MDX from a Blob/File. Use this in browser/Tauri
         * code. The Blob can be a regular `File` from a file picker, a `NativeFile`
         * / `RemoteFile` from Readest's lazy file utils, or any other Blob subclass
         * that supports `slice(start, end).arrayBuffer()`. Slices are read on
         * demand, so large dictionaries don't need to be loaded into memory upfront.
         */
        static async create(file, options) {
          const name = file.name ?? "unknown.mdx";
          const mdx = new _MDX(new BlobScanner(file), name, options);
          await mdx.init();
          return mdx;
        }
        lookup(word) {
          if (this.options.lazy && this.keywordList.length === 0) {
            return this.lookupLazy(word);
          }
          const keyWordItem = this.lookupKeyBlockByWord(word);
          if (!keyWordItem) {
            return { keyText: word, definition: null };
          }
          const finish = (def2) => {
            if (!def2) return { keyText: word, definition: null };
            return { keyText: word, definition: this.meta.decoder.decode(def2) };
          };
          const def = this.lookupRecordByKeyBlock(keyWordItem);
          return def instanceof Promise ? def.then(finish) : finish(def);
        }
        /**
         * Locate a single key without the full keywordList. Uses the per-block
         * envelope index (`keyInfoList`) to find which block could contain the
         * word, decodes just that block, then linearly scans for an exact match.
         * Robust against case/strip mismatches that would break a per-block
         * binary search.
         */
        async lookupKeyBlockByWordLazy(word) {
          const keyInfoId = this.lookupKeyInfoByWord(word);
          const tryBlock = async (i2) => {
            const block = await this.lookupPartialKeyBlockListByKeyInfoId(i2);
            return block.find((k) => this.comp(k.keyText, word) === 0);
          };
          if (keyInfoId >= 0) {
            const hit = await tryBlock(keyInfoId);
            if (hit) return hit;
          }
          const stripped = this.strip(word);
          const list = this.keyInfoList;
          for (let i2 = 0; i2 < list.length; i2++) {
            if (i2 === keyInfoId) continue;
            const info = list[i2];
            if (this.strip(info.firstKey) <= stripped && stripped <= this.strip(info.lastKey)) {
              const hit = await tryBlock(i2);
              if (hit) return hit;
            }
          }
          return void 0;
        }
        async lookupLazy(word) {
          const item = await this.lookupKeyBlockByWordLazy(word);
          if (!item) return { keyText: word, definition: null };
          const def = await this.lookupRecordByKeyBlock(item);
          if (!def) return { keyText: word, definition: null };
          return { keyText: word, definition: this.meta.decoder.decode(def) };
        }
        lookupAll(word) {
          const matchedItems = this.keywordList.filter((item) => this.comp(item.keyText, word) === 0);
          const results = matchedItems.map((item) => {
            const def = this.lookupRecordByKeyBlock(item);
            const finish = (d) => ({
              keyText: item.keyText,
              definition: d ? this.meta.decoder.decode(d) : null
            });
            return def instanceof Promise ? def.then(finish) : finish(def);
          });
          if (results.some((r) => r instanceof Promise)) {
            return Promise.all(results);
          }
          return results;
        }
        fetch(keywordItem) {
          const finish = (def2) => {
            if (!def2) return { keyText: keywordItem.keyText, definition: null };
            return { keyText: keywordItem.keyText, definition: this.meta.decoder.decode(def2) };
          };
          const def = this.lookupRecordByKeyBlock(keywordItem);
          return def instanceof Promise ? def.then(finish) : finish(def);
        }
        /**
         * search the prefix like the phrase in the dictionary
         */
        prefix(prefix) {
          const keywordList = this.associate(prefix);
          return keywordList.filter((item) => item.keyText.startsWith(prefix));
        }
        /**
         * search matched list of associate words
         */
        associate(phrase) {
          const keyBlockItem = this.lookupKeyBlockByWord(phrase, true);
          if (!keyBlockItem) return [];
          return this.keywordList.filter((keyword) => keyword.keyBlockIdx == keyBlockItem.keyBlockIdx);
        }
        /**
         * suggest the phrase with the edit distance
         */
        suggest(phrase, distance) {
          if (distance < 0 || distance > 5) {
            console.log("the edit distance should be in the range of 0 to 5");
            return [];
          }
          const keywordList = this.associate(phrase);
          const suggestList = [];
          keywordList.forEach((item) => {
            const key = this.strip(item.keyText);
            const ed = utils_default.levenshteinDistance(key, this.strip(phrase));
            if (ed <= distance) suggestList.push(item);
          });
          return suggestList;
        }
        fetch_definition(keywordItem) {
          return this.fetch(keywordItem);
        }
        /**
         * fuzzy search words list
         */
        fuzzy_search(word, fuzzy_size, ed_gap) {
          const fuzzy_words = [];
          const keywordList = this.associate(word);
          keywordList.forEach((item) => {
            const key = this.strip(item.keyText);
            const ed = utils_default.levenshteinDistance(key, this.strip(word));
            if (ed <= ed_gap) fuzzy_words.push({ ...item, ed });
          });
          fuzzy_words.sort((a, b) => a.ed - b.ed);
          return fuzzy_words.slice(0, fuzzy_size);
        }
        /**
         * search words that contain the specified substring
         */
        contains(substring, caseSensitive = false, limit = 1e3) {
          const searchKey = caseSensitive ? substring : substring.toLowerCase();
          const matchedList = [];
          for (const item of this.keywordList) {
            const keyText = caseSensitive ? item.keyText : item.keyText.toLowerCase();
            if (keyText.includes(searchKey)) {
              matchedList.push(item);
              if (matchedList.length >= limit) break;
            }
          }
          return matchedList;
        }
      };
    }
  });

  // bridge.ts
  var require_bridge = __commonJS({
    "bridge.ts"() {
      init_mdx();
      var dicts = /* @__PURE__ */ new Map();
      var activeId = null;
      function log(...args) {
        try {
          console.log("[MDICT]", ...args);
        } catch (_) {
        }
      }
      function send(reqId, data) {
        log("send", reqId, data);
        const json = JSON.stringify({ id: reqId, ...data });
        try {
          window.MdictChannel.postMessage(json);
        } catch (_) {
          try {
            console.log("MDICT_RESULT:" + json);
          } catch (_2) {
          }
        }
      }
      async function loadMDX(reqId, id, mdxUrl, mddUrl) {
        log("loadMDX start", reqId, id, mdxUrl, mddUrl);
        try {
          activeId = id;
          log("fetching MDX...", mdxUrl);
          const response = await fetch(mdxUrl);
          log("fetch response ok:", response.ok, "status:", response.status);
          if (!response.ok) {
            send(reqId, { ok: false, error: "Failed to fetch MDX: " + response.status });
            return;
          }
          const mdxBlob = await response.blob();
          log("mdxBlob size:", mdxBlob.size);
          mdxBlob.name = id + ".mdx";
          log("MDX.create starting...");
          const mdx = await MDX.create(mdxBlob, { lazy: true });
          log("MDX.create done, mdx:", !!mdx);
          dicts.set(id, mdx);
          if (mddUrl) {
            log("loading MDD...");
            try {
              const mddResp = await fetch(mddUrl);
              if (mddResp.ok) {
                const mddBlob = await mddResp.blob();
                mddBlob.name = id + ".mdd";
                const mdd = await MDX.create(mddBlob, { lazy: true });
                dicts.get(id).mdd = mdd;
                log("MDD loaded");
              }
            } catch (_) {
              log("MDD load error:", _);
            }
          }
          send(reqId, { ok: true });
        } catch (e) {
          log("loadMDX error:", (e == null ? void 0 : e.message) || String(e));
          send(reqId, { ok: false, error: (e == null ? void 0 : e.message) || String(e) });
        }
      }
      async function lookup(reqId, id, word) {
        log("lookup start", reqId, id, word);
        try {
          const dictId = id || activeId;
          log("dictId:", dictId, "dicts has key:", dicts.has(dictId || ""));
          const mdx = dicts.get(dictId || "");
          if (!mdx) {
            log("mdx not found for dictId:", dictId);
            send(reqId, { ok: false, error: "Dictionary not loaded" });
            return;
          }
          log("calling mdx.lookup...");
          let result = await mdx.lookup(word);
          log("lookup result:", !!result, result == null ? void 0 : result.keyText);
          if (!result || result.definition == null) {
            const lower = word.toLowerCase();
            if (lower !== word) {
              const r2 = await mdx.lookup(lower);
              if (r2 && r2.definition != null) result = r2;
            }
          }
          if ((!result || result.definition == null) && word.length > 0) {
            const cap = word.charAt(0).toUpperCase() + word.slice(1).toLowerCase();
            if (cap !== word && cap !== word.toLowerCase()) {
              const r3 = await mdx.lookup(cap);
              if (r3 && r3.definition != null) result = r3;
            }
          }
          if (result && result.definition != null) {
            log("sending success");
            let def = result.definition;
            const styleSheet = mdx.header && mdx.header["StyleSheet"];
            if (styleSheet && typeof styleSheet === "object" && /`\d+`/.test(def)) {
              try {
                const styled = utils_default.substituteStylesheet(styleSheet, def);
                if (styled && styled.length > 0) {
                  def = styled;
                }
              } catch (e) {
                log("stylesheet error:", e);
              }
            }
            send(reqId, { ok: true, keyText: result.keyText || word, definition: def });
          } else {
            log("sending not found");
            send(reqId, { ok: false, error: "Not found" });
          }
        } catch (e) {
          log("lookup error:", (e == null ? void 0 : e.message) || String(e));
          send(reqId, { ok: false, error: (e == null ? void 0 : e.message) || String(e) });
        }
      }
      function closeDict(reqId, id) {
        dicts.delete(id);
        if (activeId === id) activeId = null;
        send(reqId, { ok: true });
      }
      function ping() {
        return "pong:" + (self.MdictBridge ? "bridge_ok" : "bridge_missing");
      }
      function lookupSync(word) {
        const mdx = dicts.get(activeId || "");
        if (!mdx) return { error: "no_dict" };
        try {
          const keyInfos = mdx.keyInfos;
          if (!keyInfos) return { error: "no_keyInfos" };
          let lo = 0, hi = keyInfos.length - 1;
          const lowerWord = word.toLowerCase();
          while (lo <= hi) {
            const mid = lo + hi >>> 1;
            const key = keyInfos[mid].keyText || "";
            const cmp = key.localeCompare(lowerWord);
            if (cmp < 0) lo = mid + 1;
            else if (cmp > 0) hi = mid - 1;
            else return { keyText: key, found: true };
          }
          return { keyText: lowerWord, found: false };
        } catch (e) {
          return { error: (e == null ? void 0 : e.message) || String(e) };
        }
      }
      function exposeBridge() {
        const target = typeof globalThis !== "undefined" ? globalThis : typeof window !== "undefined" ? window : typeof self !== "undefined" ? self : null;
        if (target) {
          target.MdictBridge = { loadMDX, lookup, closeDict, ping, lookupSync };
          console.log("[MDICT] exposed on globalThis, MdictBridge type:", typeof target.MdictBridge);
        } else {
          console.error("[MDICT] no global object found!");
        }
      }
      exposeBridge();
      self.testResult = null;
      function testPostMessage() {
        log("Testing postMessage...");
        try {
          window.MdictChannel.postMessage(JSON.stringify({ id: "__test__", result: "postMessage_ok" }));
          log("postMessage sent ok");
        } catch (e) {
          log("postMessage error:", (e == null ? void 0 : e.message) || String(e));
        }
      }
      setTimeout(testPostMessage, 100);
    }
  });
  return require_bridge();
})();
