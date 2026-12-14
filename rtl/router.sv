`timescale 1ns/1ps
// Port numbers N=0 S=1 E=2 W=3 L=4. One physical link per port.
// A VC number stays constant for a packet across the mesh.
module router #(parameter integer VCS=2, DEPTH=4) (
    input wire clk, reset, adaptive,
    input wire [1:0] x,y,
    input wire [4:0] rx_valid, rx_vc,
    input wire [159:0] rx_data,
    output wire [5*VCS-1:0] space, give,
    input wire [5*VCS-1:0] credit,
    input wire sink_ready,
    output reg [4:0] tx_valid, tx_vc,
    output reg [159:0] tx_data,
    output wire [7:0] occupied,
    output wire blocked, alternate
);
    localparam N=0,S=1,E=2,W=3,L=4,Q=5*VCS,C=$clog2(DEPTH+1);
    if ((VCS!=1 && VCS!=2) || DEPTH<2 || DEPTH>8) begin : invalid
        initial $fatal(1,"VCS must be 1 or 2, DEPTH 2..8");
    end
    reg [C-1:0] count[0:Q-1],tokens[0:Q-1];
    reg [Q-1:0] locked,active;
    reg [2:0] owner[0:Q-1],route[0:Q-1],rr[0:4];
    reg [4:0] prefer;
    wire [31:0] front[0:Q-1];
    wire [Q-1:0] push, eligible;
    reg [Q-1:0] pop,send;
    wire [2:0] target[0:Q-1];
    assign give=pop;
    reg [2:0] winner[0:4];
    genvar g;
    generate for(g=0;g<Q;g=g+1) begin: queue
        localparam integer P=g/VCS, V=g%VCS;
        reg [31:0] fifo[0:DEPTH-1];
        reg [$clog2(DEPTH)-1:0] rd,wr;
        assign front[g]=fifo[rd];
        assign space[g]=count[g]<DEPTH;
        assign push[g]=rx_valid[P] && (rx_vc[P]==V);
        wire [1:0] dx=front[g][27:26], dy=front[g][29:28];
        wire [2:0] vertical=dy<y ? N : S;
        wire [2:0] xy=dx<x ? W : dx>x ? E : dy==y ? L : vertical;
        // West first: a west hop is mandatory until x matches. When east
        // and vertical both reduce distance, compare free downstream slots.
        wire [C-1:0] east_score=locked[E*VCS+V] ? 0 : tokens[E*VCS+V];
        wire [C-1:0] vert_score=locked[vertical*VCS+V] ? 0 : tokens[vertical*VCS+V];
        wire divert=adaptive && dx>x && dy!=y && vert_score>east_score;
        assign target[g]=active[g] ? route[g] : divert ? vertical : xy;
        wire [3:0] channel=target[g]*VCS+V;
        wire available=target[g]==L ? sink_ready : tokens[channel]!=0;
        assign eligible[g]=count[g]!=0 && available &&
            (active[g] ? locked[channel] && owner[channel]==P : !locked[channel]);

        always @(posedge clk) begin
            if(reset) begin
                count[g]<=0; tokens[g]<=DEPTH; rd<=0; wr<=0;
                active[g]<=0; locked[g]<=0; route[g]<=0; owner[g]<=0;
            end else begin
                if(push[g]) begin
                    fifo[wr]<=rx_data[P*32+:32];
                    wr<=wr==DEPTH-1 ? 0 : wr+1'b1;
                end
                if(pop[g]) begin
                    rd<=rd==DEPTH-1 ? 0 : rd+1'b1;
                    route[g]<=target[g];
                    active[g]<=!front[g][30];
                end
                case({push[g],pop[g]})
                    2'b10: count[g]<=count[g]+1'b1;
                    2'b01: count[g]<=count[g]-1'b1;
                    default: ;
                endcase
                if(P!=L) case({credit[g],send[g]})
                    2'b10: tokens[g]<=tokens[g]+1'b1;
                    2'b01: tokens[g]<=tokens[g]-1'b1;
                    default: ;
                endcase
                if(send[g]) begin
                    locked[g]<=!tx_data[P*32+30];
                    owner[g]<=winner[P];
                end
`ifndef SYNTHESIS
                if(push[g] && !space[g]) $fatal(1,"input overflow");
                if(pop[g] && (count[g]==0 || front[g][31]==active[g])) $fatal(1,"framing");
                if(P!=L && ((send[g] && tokens[g]==0) ||
                    (credit[g] && tokens[g]==DEPTH && !send[g]))) $fatal(1,"credit bounds");
`endif
            end
        end
    end endgenerate

    // Two-stage separable allocator. Only eligible queues enter arbitration.
    reg [4:0] chosen,request;
    reg [7:0] used;
    reg detour;
    integer p,v,o,j,k,id;
    always @* begin
        used=0; chosen=0; request=0;
        for(p=0;p<Q;p=p+1) used=used+count[p];
        for(p=0;p<5;p=p+1) begin
            for(v=0;v<VCS;v=v+1)
                if(eligible[p*VCS+v]) begin
                    if(!request[p] || prefer[p]==v) chosen[p]=v;
                    request[p]=1;
                end
        end
        tx_valid=0; tx_vc=0; tx_data=0; send=0; pop=0; detour=0; id=0;
        for(o=0;o<5;o=o+1) begin
            winner[o]=0;
            for(j=0;j<5;j=j+1) begin
                k=rr[o]+j;
                if(k>=5) k=k-5;
                id=k*VCS+chosen[k];
                if(!tx_valid[o] && request[k] && target[id]==o) begin
                    tx_valid[o]=1;
                    tx_vc[o]=chosen[k];
                    tx_data[o*32+:32]=front[id];
                    winner[o]=k;
                    send[o*VCS+chosen[k]]=1;
                    pop[id]=1;
                    if(!active[id] && front[id][27:26]>x && (o==N || o==S)) detour=1;
                end
            end
        end
    end
    assign occupied=used;
    assign blocked=|( ~eligible & nonempty );
    assign alternate=detour;
    wire [Q-1:0] nonempty;
    generate for(g=0;g<Q;g=g+1) begin: flag
        assign nonempty[g]=count[g]!=0;
    end endgenerate
    integer r;
    always @(posedge clk) begin
        if(reset) begin
            prefer<=0;
            for(r=0;r<5;r=r+1) rr[r]<=0;
        end else for(r=0;r<5;r=r+1) begin
            if(tx_valid[r]) rr[r]<=winner[r]==4 ? 0 : winner[r]+1'b1;
            if(VCS==2 && pop[r*VCS]) prefer[r]<=1;
            else if(pop[r*VCS+VCS-1]) prefer[r]<=0;
        end
    end
endmodule
