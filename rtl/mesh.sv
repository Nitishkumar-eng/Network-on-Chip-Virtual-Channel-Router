`timescale 1ns/1ps
module mesh #(parameter integer SIDE=2, VCS=2, DEPTH=4,
              localparam integer T=SIDE*SIDE)(
    input wire clk,reset,adaptive,
    input wire [T-1:0] inject, inject_vc, accept,
    input wire [32*T-1:0] in_flit,
    output wire [T-1:0] ready, eject, eject_vc,
    output wire [32*T-1:0] out_flit,
    output wire [8*T-1:0] used_slots,
    output wire [T-1:0] blocked, alternate,
    output wire [T*5-1:0] links,
    output wire [T*160-1:0] link_data
);
    if(SIDE!=2 && SIDE!=4) begin : invalid
        initial $fatal(1,"SIDE must be 2 or 4");
    end
    wire [4:0] valid[0:T-1],vc[0:T-1];
    wire [159:0] data[0:T-1];
    wire [5*VCS-1:0] give[0:T-1];
    genvar i,p;
    generate for(i=0;i<T;i=i+1) begin: tile
        localparam integer X=i%SIDE,Y=i/SIDE;
        wire [4:0] rv,rc;
        wire [159:0] rd;
        wire [5*VCS-1:0] credits,free_slots;
        for(p=0;p<4;p=p+1) begin: neighbor
            localparam integer OTHER=i+(p==0 ? -SIDE : p==1 ? SIDE : p==2 ? 1 : -1);
            localparam integer BACK=p^1;
            if((p==0 && Y==0)||(p==1 && Y==SIDE-1)||
               (p==2 && X==SIDE-1)||(p==3 && X==0)) begin: edge_port
                assign rv[p]=0;
                assign rc[p]=0;
                assign rd[32*p+:32]=0;
                assign credits[p*VCS+:VCS]=0;
`ifndef SYNTHESIS
                always @(posedge clk) if(!reset && valid[i][p]) $fatal(1,"off mesh");
`endif
            end else begin: internal
                assign rv[p]=valid[OTHER][BACK];
                assign rc[p]=vc[OTHER][BACK];
                assign rd[32*p+:32]=data[OTHER][32*BACK+:32];
                assign credits[p*VCS+:VCS]=give[OTHER][BACK*VCS+:VCS];
            end
        end
        assign ready[i]=free_slots[4*VCS+inject_vc[i]] && !reset;
        assign rv[4]=inject[i] && ready[i];
        assign rc[4]=inject_vc[i];
        assign rd[128+:32]=in_flit[i*32+:32];
        assign credits[4*VCS+:VCS]=0;
        assign eject[i]=valid[i][4];
        assign eject_vc[i]=vc[i][4];
        assign out_flit[32*i+:32]=data[i][128+:32];
        assign used_slots[i*8+:8]=occupancy;
        wire [7:0] occupancy;
        assign links[5*i+:5]=valid[i];
        assign link_data[160*i+:160]=data[i];
        router #(.VCS(VCS),.DEPTH(DEPTH)) r(
            .clk(clk),.reset(reset),.adaptive(adaptive),.x(X[1:0]),.y(Y[1:0]),
            .rx_valid(rv),.rx_vc(rc),.rx_data(rd),.space(free_slots),
            .give(give[i]),.credit(credits),.sink_ready(accept[i]),
            .tx_valid(valid[i]),.tx_vc(vc[i]),.tx_data(data[i]),
            .occupied(occupancy),.blocked(blocked[i]),.alternate(alternate[i]));
    end endgenerate
endmodule
