# USB Host Quick Start Guide

## Running the Test

The USB test is now automatically included in `main()`. When you run your program:

```
1. Display and graphics initialization (unchanged)
2. USB Test Section starts:
   - Sends 3 SOF tokens
   - Sends an IN token to addr=0, endpoint=0
   - Sends a SETUP packet with GET_DESCRIPTOR request
   - Waits for and logs any responses
3. Program ends
```

## Using USB Functions in Your Code

### Sending Raw Bytes

```fpl
usb_send_byte(0xAB)  # Send a single byte
```

### Sending Token Packets (OUT, IN, SETUP, SOF)

```fpl
# Send IN token to device at address 1, endpoint 2
usb_send_in_token(1, 2)

# Send OUT token with data
val data = new Array<Char>(4)
data[0] = 0x11 as Char
data[1] = 0x22 as Char
data[2] = 0x33 as Char
data[3] = 0x44 as Char
usb_send_out_token(1, 2, data, 4)

# Send SETUP token (control transfers)
val setup_req = new Array<Char>(8)
# ... fill in setup data ...
usb_send_setup_packet(0, 0, setup_req)
```

### Reading Responses

```fpl
val byte = usb_read_byte()
if byte != -1
    kprintf("Received: %02x\n", byte)
```

## USB Setup Request Format

For SETUP packets (8 bytes total):

```
Byte 0: bmRequestType
  - Bit 7: Direction (0=Host-to-Device, 1=Device-to-Host)
  - Bits 6-5: Type (0=Standard, 1=Class, 2=Vendor)
  - Bits 4-0: Recipient (0=Device, 1=Interface, 2=Endpoint, 3=Other)

Byte 1: bRequest
Byte 2: wValue (low byte)
Byte 3: wValue (high byte)
Byte 4: wIndex (low byte)
Byte 5: wIndex (high byte)
Byte 6: wLength (low byte)
Byte 7: wLength (high byte)
```

### Common Requests

**GET_DESCRIPTOR (read device info)**
```
bmRequestType = 0x80  (Device-to-Host, Standard, Device)
bRequest = 0x06
wValue = 0x0100       (Device Descriptor)
wIndex = 0x0000
wLength = 0x0040      (64 bytes max)
```

**GET_STATUS**
```
bmRequestType = 0x80  (Device-to-Host, Standard, Device)
bRequest = 0x00
wValue = 0x0000
wIndex = 0x0000
wLength = 0x0002
```

## Monitoring with Logic Analyzer

Expected signal patterns:

### SYNC Byte (0x80)
- After bit destuffing in hardware
- Provides clock recovery edges
- Each packet starts with SYNC

### PID Bytes (Packet ID)
- 0xE1 = TOKEN_OUT
- 0x69 = TOKEN_IN
- 0x2D = TOKEN_SETUP
- 0xC3 = DATA0
- 0x4B = DATA1
- 0xD2 = ACK (handshake)
- 0x5A = NAK (handshake)
- 0xA5 = SOF

### Device Response
If a USB device is connected and responds:
- Look for SYNC + PID + data pattern
- ACK responses will be: SYNC(0x80) + ACK(0xD2)
- NAK responses will be: SYNC(0x80) + NAK(0x5A)

## Troubleshooting

### No Response from Device
1. Verify SYNC bytes are being transmitted
2. Check PID bytes are correct
3. Ensure voltage levels are correct (D+ and D- differential)
4. Try connecting to a different USB device
5. Check for timeout - device may need more time to respond

### Corrupted Data
1. Verify bit stuffing is working in hardware
2. Check FIFO isn't overflowing
3. Ensure no clock skew between transmit and receive clocks
4. Monitor D+ and D- lines for proper differential signaling

## CRC Implementation (Now Implemented!)

**CRC5 (for token packets):**
- ✅ Implemented in `usb_crc5(addr, endpoint)`
- Polynomial: 0x05 (CRC-5-USB)
- Input: 11 bits (address + endpoint)
- Output: 5 bits automatically appended to token
- Used in: OUT, IN, SETUP, SOF tokens

**CRC16 (for data packets):**
- ✅ Implemented in `usb_crc16(data, length)`
- Polynomial: 0xA001 (CRC-16-CCITT reversed)
- Input: Payload bytes
- Output: 16 bits automatically appended to payload
- Used in: DATA0, DATA1 packets

Both CRC functions are automatically called by the packet transmission functions. See [USB_CRC_IMPLEMENTATION.md](USB_CRC_IMPLEMENTATION.md) for details.

## File Locations

- Main USB functions: [usb.fpl](usb.fpl)
- Test code: [main.fpl](main.fpl) (look for "USB Testing" section)
- Hardware registers: [hwregs.fpl](hwregs.fpl)
