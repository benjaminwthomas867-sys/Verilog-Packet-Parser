page with historic data: https://emi.nasdaq.com/ITCH/Nasdaq%20ITCH/
I used: 01302020.NASDAQ_ITCH50.gz but this should work for any of the files.

***You need to extract the files as they are in a compressed format*** This 5gb file extracted to about 12gb.

read the reference pdf for the structure of a moldudp64 packet 

Testbench is setup to run using the "Itch_small.hex" file as it contains around 100,000 captured packets as opposed to the c. 170 million in the file.

To run the program: 

iverilog -g2005 -o sim parser.v testbench.v
vvp sim
gtkwave parser_tb.vcd                    To view the waveforms.
