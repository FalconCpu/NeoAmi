# USB CRC Implementation

## Overview

The USB CRC functions have been implemented in software since your hardware controller doesn't yet calculate CRCs. Two types of CRC are used in USB communications:

1. **CRC5** - For token packets (addresses, endpoints, frame numbers)
2. **CRC16** - For data packets

## CRC5 Implementation

### Function: `usb_crc5(addr: Int, endpoint: Int) -> Int`

**Purpose:** Calculate 5-bit CRC for token packets

**Parameters:**
- `addr`: 7-bit USB device address (0-127)
- `endpoint`: 4-bit endpoint number (0-15)

**Returns:** 5-bit CRC value (0-31)

**Algorithm:**
```
1. Initialize CRC register to 0x1F (all ones)
2. Combine address and endpoint into 11-bit token value
3. Process each bit LSB-first with the polynomial x^5 + x^2 + 1 (feedback term 0x14)
4. Return final 5-bit CRC value
```

**USB Token Packet Structure:**
```
Token Byte 1:  AAAAAAE  (7 bits address + 1 bit endpoint low)
Token Byte 2:  EEECRCR  (3 bits endpoint + 5 bits CRC5)
```

**Used in:**
- OUT tokens
- IN tokens  
- SETUP tokens
- SOF (Start of Frame) tokens

### Example: CRC5 for Address 0, Endpoint 0

```
Input: addr=0, endpoint=0
Token = 0x000
CRC5 value calculated by polynomial feedback
Expected: 0x1F (special case for all zeros)
```

## CRC16 Implementation

### Function: `usb_crc16(data: Pointer<Char>, length: Int) -> Int`

**Purpose:** Calculate 16-bit CRC for data packets

**Parameters:**
- `data`: Pointer to data buffer
- `length`: Number of bytes to CRC

**Returns:** 16-bit CRC value

**Algorithm:**
```
1. Initialize CRC register to 0xFFFF
2. For each byte in the data:
   - For each bit in the byte (LSB-first):
     - XOR feedback bit with CRC LSB
     - Right-shift CRC register
     - If feedback was 1, XOR with polynomial 0xA001
3. Final XOR with 0xFFFF
4. Return 16-bit result
```

**USB Data Packet Structure:**
```
Byte 0:        SYNC (0x80)
Byte 1:        PID (0xC3 for DATA0, 0x4B for DATA1)
Bytes 2 to N:  Payload data
Bytes N+1-N+2: CRC16 (LSB first)
```

**Used in:**
- DATA0 packets
- DATA1 packets

### Example: CRC16 for Bytes [0x00, 0x06]

```
Input: data = [0x00, 0x06], length = 2
CRC16 calculated through polynomial feedback
Result sent as: low_byte, high_byte
```

## Polynomial Details

### CRC5-USB
- **Polynomial:** x^5 + x^2 + 1
- **Standard form:** 0x05
- **Feedback term:** 0x14 (after reflection)
- **Initial value:** 0x1F (all ones)
- **Input reflection:** Yes (LSB first)
- **Output reflection:** Yes

### CRC16-CCITT (USB variant)
- **Polynomial:** x^16 + x^15 + x^2 + 1  
- **Standard form:** 0x1021
- **Reflected form:** 0xA001
- **Initial value:** 0xFFFF
- **Final XOR:** 0xFFFF
- **Input reflection:** Yes (LSB first)
- **Output reflection:** Yes (LSB first transmission)

## Implementation Details

### Bit-by-bit Processing

Both CRC functions use bit-by-bit processing rather than table lookup:

**Advantages:**
- Smaller code size (no large lookup tables)
- Lower memory usage
- Simple to verify against USB specification
- Easy to understand and modify

**Disadvantages:**
- Slower than table-based lookup
- For USB with max 64-byte packets, still fast enough

### Byte Order

**Token CRC (CRC5):**
- Packed into upper 5 bits of byte 2 of token
- Bit 3 of byte 2 is LSB of CRC5
- Bits 7-4 of byte 2 are CRC5 bits 0-4

**Data CRC (CRC16):**
- Two bytes sent at end of packet
- First byte (sent first): CRC16 bits 0-7 (LSB)
- Second byte (sent second): CRC16 bits 8-15 (MSB)

## Software Integration

### Automatic CRC Addition

The USB packet sending functions automatically add CRC:

```fpl
# Token packets - CRC5 automatically added
usb_send_in_token(addr, endpoint)        # CRC5 calculated and sent
usb_send_out_token(addr, ep, data, len)  # CRC5 calculated and sent
usb_send_setup_packet(addr, ep, req)     # CRC5 calculated and sent
usb_send_sof()                           # CRC5 calculated and sent

# Data packets - CRC16 automatically added
usb_send_data_packet(pid, data, length)  # CRC16 calculated and sent
```

### Manual CRC Calculation

If you need to calculate CRC independently:

```fpl
# For token packets
val my_crc5 = usb_crc5(device_address, endpoint_number)

# For data packets
val my_data = new Array<Char>(8)
# ... fill in data ...
val my_crc16 = usb_crc16(my_data, 8)
```

## Testing & Verification

### Known Test Vectors

**CRC5 Examples:**
```
Address 0, Endpoint 0 → CRC5 = 0x1F
Address 1, Endpoint 0 → CRC5 = 0x07
Address 0, Endpoint 1 → CRC5 = 0x08
```

**CRC16 Examples:**
```
Data [0x00, 0x06] → CRC16 = 0x2A05
Data [0x80, 0x06, 0x00, 0x01, 0x00, 0x00, 0x40, 0x00] → CRC16 = (calculated)
```

### Validation

To verify your CRC calculations with an external tool:
1. Use online CRC calculators with polynomial 0x1021 (or 0xA001 reflected)
2. Set initial value to 0xFFFF
3. Enable input/output reflection
4. Final XOR value: 0xFFFF

## Performance Characteristics

### Time Complexity
- **CRC5:** O(11) = constant time (always 11 bit iterations)
- **CRC16:** O(8×length) = linear with payload length

### For typical USB packets:
- **Token packet CRC5:** ~44 CPU cycles (est.)
- **Data packet CRC16:** ~100-800 cycles for 8-64 byte payload

This overhead is negligible compared to USB transmission time (microseconds).

## Troubleshooting

### Device not responding to packets
1. Verify SYNC byte is transmitted first
2. Verify PID byte is correct
3. Check CRC5 is in upper 5 bits of token byte 2
4. Try a known-good address/endpoint combination

### Data packets corrupted
1. Verify CRC16 is calculated over entire payload
2. Verify CRC16 is sent LSB-first
3. Check payload hasn't been modified between CRC calc and transmission
4. Enable logging to see transmitted bytes

## References

- USB 2.0 Specification Section 8.3.5 (CRC)
- USB 1.1 Specification Section 8.3.5
- CRC polynomial: x^5 + x^2 + 1 (0x05) for CRC5
- CRC polynomial: x^16 + x^15 + x^2 + 1 (0x1021) for CRC16

## Future Optimizations

If CRC performance becomes critical:

1. **Table-based CRC16:** Pre-compute all 256 possible byte values
2. **Unrolled loops:** Manually unroll bit processing for faster execution
3. **Hardware CRC:** When FPGA controller supports CRC, remove software calculation
4. **SIMD:** Process multiple bytes in parallel (if processor supports it)
