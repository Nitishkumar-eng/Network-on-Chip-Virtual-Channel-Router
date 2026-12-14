`timescale 1ns/1ps
module traffic #(parameter integer SIDE=2,VCS=2,DEPTH=4);
    localparam T=SIDE*SIDE;
    bit clk,reset=1,adaptive;
    reg [T-1:0] inject,inject_vc,accept;
    reg [32*T-1:0] in_flit;
    wire [T-1:0] ready,eject,eject_vc,blocked,alternate;
    wire [32*T-1:0] out_flit;
    wire [8*T-1:0] used_slots;
    wire [T*5-1:0] links;
    wire [T*160-1:0] link_data;
    mesh #(.SIDE(SIDE),.VCS(VCS),.DEPTH(DEPTH)) dut(.*);
    // Input records: due cycle, source, packet header, length and VC.
    integer due[0:65535],lens[0:65535],channel[0:65535];
    reg [31:0] header[0:65535];
    integer first[0:T-1],limit[0:T-1],offset[0:T-1];
    integer fd,logfd,c,i,p,n,a,b,d,v,rc,total,done,cycles,stride,taken;
    integer occ,bl,alt,used,waiting,received,stalled,peak,busy;
    reg [31:0] h;
    string tracefile,logfile;
    initial begin
        if(!$value$plusargs("trace=%s",tracefile) || !$value$plusargs("out=%s",logfile) ||
           !$value$plusargs("cycles=%d",cycles)) $fatal(1,"missing arguments");
        adaptive=$test$plusargs("adaptive");
        fd=$fopen(tracefile,"r"); logfd=$fopen(logfile,"w");
        if(!fd || !logfd) $fatal(1,"files");
        total=0; done=0; n=0;
        for(i=0;i<T;i=i+1) begin
            first[i]=n; offset[i]=0;
            rc=$fscanf(fd,"%d\n",b);
            if(rc!=1) $fatal(1,"header");
            limit[i]=n+b;
            while(n<limit[i]) begin
                rc=$fscanf(fd,"%d %h %d %d\n",a,h,d,v);
                if(rc!=4 || n>=65536 || v>=VCS) $fatal(1,"bad record");
                due[n]=a; header[n]=h; lens[n]=d; channel[n]=v;
                n=n+1; total=total+d;
            end
        end
        $fclose(fd);
        inject=0; inject_vc=0; accept=0; in_flit=0;
        repeat(3) begin #5 clk=1; #5 clk=0; end
        reset=0;
        for(c=0;c<cycles+total*8+200;c=c+1) begin
            inject=0; inject_vc=0; in_flit=0;
            for(i=0;i<T;i=i+1) begin
                // Every sink periodically withholds service for three clocks.
                accept[i]=(c+7*i)%37>=3;
                n=first[i];
                if(n<limit[i] && due[n]<=c) begin
                    inject[i]=1; inject_vc[i]=channel[n];
                    h=header[n]; h[31]=offset[i]==0; h[30]=offset[i]+1==lens[n];
                    h[5:0]=offset[i]; in_flit[32*i+:32]=h;
                end
            end
            #4;
            occ=0; bl=0; alt=0; waiting=0; received=0;
            for(i=0;i<T;i=i+1) begin
                occ=occ+used_slots[i*8+:8]; bl=bl+blocked[i]; alt=alt+alternate[i];
                if(inject[i] && ready[i]) begin
                    $fdisplay(logfd,"I %0d %0d %08x",c,i,in_flit[32*i+:32]);
                    offset[i]=offset[i]+1;
                    if(offset[i]==lens[first[i]]) begin
                        first[i]=first[i]+1; offset[i]=0;
                    end
                end else if(inject[i]) waiting=waiting+1;
                if(eject[i]) begin
                    if(!accept[i]) $fatal(1,"stall violation");
                    $fdisplay(logfd,"O %0d %0d %08x %0d",c,i,out_flit[32*i+:32],eject_vc[i]);
                    done=done+1; received=received+1;
                end
                for(p=0;p<4;p=p+1) if(links[i*5+p])
                    $fdisplay(logfd,"H %0d %0d %08x %0d",c,i,link_data[i*160+p*32+:32],p);
            end
            $fdisplay(logfd,"C %0d %0d %0d %0d %0d %0d",c,occ,bl,waiting,received,alt);
            #1 clk=1; #5 clk=0;
            if(c>=cycles && done==total && occ==0) begin
                $fclose(logfd);
                $finish;
            end
        end
        $fatal(1,"drain timeout");
    end
endmodule
