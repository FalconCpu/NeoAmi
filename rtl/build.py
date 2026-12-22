#!/usr/bin/python3
import subprocess
import re
import glob

# --- Configuration ---
sv_files = glob.glob("*/*.sv")

exclude_files = ["gemma/regfile_ram.sv", "gemma/sophie_word_fifo.sv", "top/cpu.sv", "top/sophie.sv", "top/iris.sv", 
                 "top/gemma.sv", "top/sdram.sv", "top/sdcard.sv"]

# Normalise separators so matching works with either "/" or "\\" paths
def norm(path):
    return path.replace("\\", "/")

exclude_set = {norm(f) for f in exclude_files}
sv_files = [f for f in sv_files if norm(f) not in exclude_set]

#print(f"Found {len(sv_files)} SystemVerilog files:\n" + "\n".join(sv_files))
command = ["iverilog", "-pfileline=1", "-g2012", "-I", "./cpu", "-I", "./gemma", "-I", "./top", "-s", "tb"] + sv_files
pattern1 = re.compile(r"^.*constant selects in always.*$")
pattern2 = re.compile(r"^.*cannot be synthesized in an always_ff process.*$")
pattern3 = re.compile(r"^.*cannot be synthesized in an always_comb process.*$")

# --- Run the command ---
try:
    result = subprocess.run(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,  # capture stderr too; change to subprocess.PIPE if you want to separate them
        text=True,
        check=False  # set to True to raise an error on non-zero exit codes
    )

    # --- Filter and print output ---
    for line in result.stdout.splitlines():
        if (not pattern1.search(line)) and (not pattern2.search(line) and (not pattern3.search(line))):
            print(line)

except FileNotFoundError:
    print(f"Error: Command not found: {command[0]}")
except Exception as e:
    print(f"An error occurred: {e}")
