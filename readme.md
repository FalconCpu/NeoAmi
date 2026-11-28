# NeoAmi

This is my attempt to imagine what a next generation Amiga might have looked like in the mid 1990's, and build it, from scratch, on an  FPGA.

There are documents from Commodore availible of Dave Haynie's site which give some insights into 
Commodore's engineer's plans for the future of the Amiga platform. There was the AAA chipset, and a slighly further ahead there was the Hombre chipset, which only got as far as feasibility studies and early design concepts.

So this design is loosely based on Hombre - but adapted as I see fit for my own NeoAmi vision.

> My interest is more to design and build a complete computer system from scratch, rather than being truly authentic. So while the design is inspired by the Amiga, I'm going to completely ignoring all backwards compatability issues. 

## Display hardware and Sprites

In particular, we see in the earliest Hombre design documents the plan was to support a 16 sprites, then in later documents this was cut down to 8 sprites, and in the final version just
a single sprite (for the mouse pointer). In an interview, Ed Hepler said he noted that programs either want lots of sprites, or very few, but rarely an intermediate number. And since Hombre couldn't afford supporting a huge number of sprites it was decided to save on sprite hardware. 

My view is that a more interesting approach is to go the other way. The Amiga was pretty
much defined by its advanced graphics and multimedia capabilities, particularly its use of sprites and the blitter for fast graphics operations. To me, reading the Hombre design documents, it feels rather underwhelming in comparison, deliberately scaling back the very features that made the Amiga unique.

Hombre already planned to use a scanline buffer to decouple raster fetch from scanout - this was to allow more flexibility in supporting different graphics resolutions on fixed scanrate monitors. But as a side benefit - it also allows for graphics elements to be rendered in an arbitary order - rather than having being subject to the exacting timing constraints of the raster scan.

So I make use of this by implemnting a display list type structure - where an almost unlimited number of graphics elements (subject to memory bandwidth) can be composited onto a scanline buffer before being output to the display. This is basically taking the Amiga's Copperlist and 
taking it to the next level - which to me feels more Amiga-esque than Hombre's plan to have 4 fixed playfields. 

## Gatecount

I'm using a Terasic DE1 Development board, a modern budget FPGA board primarily targetted at students and hobbyists. The board has a CycloneV FPGA, a mid-range device from Altera (now Intel). This FPGA has 88K LUT6s (LUT's beign the building blocks inside an FPGA). A LUT6 is roughly equivalent to 2.5 ASIC gates, so my FPGA is roughly 220K ASIC gates.

For comparison, the OCS chip set (Agnus, Denise, Paula, Gary and the 68000 CPU) was roughly 40K ASIC gates. Ie this FPGA capacity is roughly 5 times the size of the original Amiga chip set. Assume Moore's law, with a doubling of transistor count every 1.5-2 years, So this FPGA represents roughly 5 years of progress in silicon technology. If we regard the original Amiga as commercially availible in 1988 design, then this FPGA is roughly equivalent to a commercial 1993 chipset design.

[ And as a further datapoint, ASICs with 1M gates became commercially available around 1996, so agian this FPGA is roughly equivalent to a 1993 design. ]

The desgign constraints are very different between custom silicon and an FPGA - implementation details will differ greatly, but total hardware resources should be similar. 

All this is to say, in my viwe, something that can be implemented on a CycloneV FPGA, would likely have been implementable around 1993 as a custom silicon chipset.

## Alternate history

So lets imagine an alternative history, where Commodore had prioritized R&D throughout the Amiga's life cycle. So the chipset revisions would have come at 2 year intervals. OCS in 1985, ECS in 1987, AGA in 1989 and AAA in 1991. Thus around 1993 we would be looking at a next generation Amiga chipset - which I've called the NeoAmi.

In the real timeline, Commodore started working on the AAA chipset, then drastically scaled back to produce AGA. So in this alternate history, lets assume AGA was planned from the start as a stop-gap measure, and AAA was the real next generation Amiga chipset.

## AA chipset

From what we know of the AAA chipset, it was fully 32 bit architecture. A 32-bit CPU (probably a 68020 or 68030), connected to a 32-bit wide memory bus, with 32-bit wide graphics and audio subsystems. 

One big change we know that was planned was that the AAA would decouple the system clock from the video clock. The AAA architecture used a scanline based video system, where a whole scanline of pixels was loaded into a line buffer, and then the video system would read from this line buffer at the video clock rate. The A4000 already contained a primitive version of this, for the scan doubler, as a bolted on extra chip. The AAA would have integrated this into the chipset from the start, and would have allowed for a much more flexible video system.

One big advantage of this scanline based video system is that it allows for a much more flexible graphics system. Since we can now decouple the memory fetch from the video output - we are no longer constrained to fetching pixels in the order they are displayed on the screen. This allows for a more flexible graphics system, where we can combine multiple objects into a single output frame on the fly. We know Commodore were planning to use this to allow mixing resolutions on the screen, and probably also to allow for more advanced sprite systems.

## The IRIS graphics system

So for the next generation Amiga, I've assumed we lean heavily on the scanline based video system from AAA and take it to the next level. I've called this next gen graphics chip IRIS (Interpolated Raster Image Synthesizer).

We merge the Amiga concept of bitplanes and sprites into a single graphics system. Now each scanline of the output frame is composed of up to 256 objects, where each object can be a rectangular or triangular shape, and can be filled with either a bitmap or Gouraud shadeding. 

Bitmaps can be either 8-bit color indexed, or RGB565 true color. Bitmap graphics can be scaled and rotated on the fly (affine transforms)

Depth ordering of the objects is handled in hardware, by means of a scanline Z buffer. Each object can be assigned a Z value (or gradient), and the IRIS chip will automatically handle the depth ordering of pixels. 

Bitmaps are stored in chunky format rather than planar format. 

> Any real Amiga at the time would have had to support planar graphics for backwards compatability. But I'm not going to bother with backwards compatability, and will use chunky graphics throughout.  Even Commodore's Hombre chipset was designed with chunky graphics in mind.


## The CPU

It is clear that Commodore were planning to move away from the 68k CPU architecture, and towards a RISC based CPU. We know within Commodore there were competing proposals, with one proposing the use of the PowerPC architecture and another PA-RISC.

However my own personal project prior to this was to design a CPU from scratch. And so I've decided to use that design here (my project my rules).

The F32 is a 32-bit RISC CPU, with a 32-bit instruction set, 32-bit registers and a 32-bit data bus. It has a 4 stage pipeline (fetch, decode, execute, writeback), and uses a scoreboard based in-order issue, out-of-order completion.

It has a 16kB direct mapped instruction cache, and a 16kB direct mapped data cache (write-through, no allocate on write). The CPU runs at 125MHz, which is on the high end of what was possible in 1993, but not unreasonable (the 200Mhz version of DEC Alpha launched in Feb 1993). 

The CPU has a region based memory protection system, but no MMU. This fits with the Amiga philosophy of tasks running in a single address space, yet still providing some level of memory protection.  

It supports floating point operations, but using the same registers as the integer operations (Like RISC-V Zfinx). This again fits the Amiga - where floating point operations were not common. 

My FPGA board has 64MB of SDRAM, which is more than enough for a 1993 system.  Running at 125MHz, the SDRAM system can provide a peak bandwidth of 250MB/s.

> SDRAM at this speed would not have been available in 1993, but a real system at that time would have used wider memory buses, and Amiga style Chip- and Fast- Banks to allow CPU and custom chips to access memory simultaneously. So this represents roughly the same memory bandwidth as a 1993 system would have had, just in different form factor.

## GEMMA (GEometry and Matrix Manipulation Accelerator)

I'm in two minds about whether an Amiga system of this era would have benefited from a dedicated geometry and matrix manipulation accelerator. On one hand, the CPU could handle these calculations, but on the other hand, offloading them to a dedicated accelerator could free up the CPU for other tasks and improve overall system performance- and given the way the Amiga handled custom chips for graphics and audio, it seems in line with the system's design philosophy.

Currently in this design I have a chip called GEMMA (GEometry and Matrix Manipulation Accelerator) - but currently it only contains an Amiga style blitter - but now enhanced to support Affine transformations (scaling, rotation and translation) and clipping regions on bitmaps.

## The Audio system

Commodore specced Hombre to have 12 channels of PCM audio (basically 3X Paula), plus 2 channel direct from the CDROM drive, and 2 channels from an optional Video codec. For now I've just implemented 16 channels of PCM audio.

## Blitter and Copper

A system isn't a true Amiga without a blitter and copper. We know AAA was planning a significant overhaul of the blitter, moving away from the Amiga's word oriented blitter, to a more pixel oriented blitter. 

This section is still work in progress. Currently the implemented blitter (part of the Gemma chip) supports rectangular fills only. It will eventually be enhanced to support more complex operations such as bit block transfers (BitBlt), affine transformations (scaling, rotation and translation), and text rendering.

The Copper is similar to the classic amiga, but now 32-bit rather than  16-bit. It is implemented as part of the SOPHIE chip. 


## Project architecture

The project is split into several sub-projects, each of which is more or less independent of the others. 

* Top 
   * Top level system, combining all the sub-projects into a single system

* CPU
  * 32 bit RISC CPU, inspired by RISC-V, but designed from scratch.
  * 125MHz clock speed
  * 32 bit instructions, 32 bit registers, 32 bit data bus.
  * Scoreboard based in-order issue, out-of-order completion.
  * 4 stage pipeline (fetch, decode, execute, writeback)
  * Region based memory protection, (no MMU).
  * 16kB Direct mapped instruction cache
  * 16kB Direct mapped Data cache (write-through, no allocate on write)

* SDRAM Controller
   * Interfaces with an external SDRAM chip
   * 16 bit wide, 125MHz clock speed
   * 16 byte burst length  - giving a peak bandwidth of 250MB/s
   + Historical Context: SDRAM at this speed would not have been available in 1995, but a real system at that time would have used wider memory buses, and Amiga style Chip- and Fast- Banks. So this should give roughly the same memory bandwidth as a 1995 system would have had, just in a more modern form factor.

* IRIS (Interpolated Raster Image Synthesizer)
    * Graphics "custom chip" for the NeoAmi
    * Provide the signals to drives an external VGA monitor
    * 640x480 resoultion with 24 bit color depth, 60Hz refresh rate
    * Composes an output image from multiple sources on the fly
    * Supports up to 256 objects per scanline, 
    * Objects can be filled with:-
        * 8-bit color indexed bitmap (4 palette banks)
        * RGB565 bitmap
        * 24-bit RGB888 Gouraud shaded
        * Texture mapped, (with bilinear filtering)
    * Affine transformations, including scaling and rotation
    * Z-ordering of layers in hardware
    * Cliping to a user defined rectangular region

* SOPHIE (SOund and Peripheral Hardware IntEgration)
    * responsible for arbitrating access to the memory bus, decoding the memory addresses and interfacing with the peripherals.
    * 16-channel PCM audio output
    * Copper co-processor for handling display effects and synchronization with the video output
    * Handles UART, PS/2 keyboard and mouse, and other peripherals.
    * SDCard interface for external storage (an actual Amiga would have had IDE hard disk drive - but I'm using and SDCard instead)
    
* GEMMA (GEometry and Matrix Manipulation Accelerator) (Under consideration)
    * Under consiStill very much a work in progress
    * 3D graphics accelerator
    * Performs 3D transformations on vertices, including lighting calculations, 3D clipping and perspective division
    * Outputs transformed vertices in a format that can be used by the IRIS graphics system

* Compiler - my own FPL (Falcon Programming Language), with a Kotlin like syntax over C like semantics. 
    * Strong static typed, with type inference and path dependent type refinement
    * Compiles to native code for the Falcon CPU
    * Explicit memory management - new and free, no garbage collection
    * Null safety built in to the type system
    * Errors as values
    * Support for Classes, Gernerics, Structs, Enums, Arrays and Tuples. 
