This directory is for simulating the boards code using qemu.  
Will set up a ST7789 driver which will push fake
gyro and acceleration readings over the same interface that the real hardware uses.
We even may accept input to this driver from an ouside source and interpolate 
a reading for the board/real code.  This is known as injection.

The LSM6DSOX IMU measures acceleration along x, y, and z (m/s^2). 
It also picks up the rotation rate about x, y, and z (deg/s).
This means we get 6 different values from the sensor. Each is a 16bit signed integer.
That is 12 bytes total for each sensor update. value = (int16_t)((XH << 8) | XL)

