// Taken unchanged from Hoopsidian: Horns from Shared/Resources/StarterPlays.json,
// Star Passing from Shared/Resources/ActivityLibrary.json. Court metres.

export const horns = {
 "en": "Horns",
 "zh": "牛角战术",
 "steps": [
  {
   "caption": "Set",
   "text": "1 brings it to the top. 4 and 5 at the elbows, 2 and 3 in the corners. 5 steps up to set the ball screen.",
   "offense": [
    {
     "number": 1,
     "at": {
      "x": 7.5,
      "y": 9.4
     }
    },
    {
     "number": 4,
     "at": {
      "x": 5.05,
      "y": 5.8
     }
    },
    {
     "number": 5,
     "at": {
      "x": 9.95,
      "y": 5.8
     }
    },
    {
     "number": 2,
     "at": {
      "x": 13.9,
      "y": 1.0
     }
    },
    {
     "number": 3,
     "at": {
      "x": 1.1,
      "y": 1.0
     }
    }
   ],
   "ball": 1,
   "defense": [],
   "actions": [
    {
     "kind": "screen",
     "player": 5,
     "path": [
      {
       "x": 9.95,
       "y": 5.8
      },
      {
       "x": 8.4,
       "y": 8.7
      }
     ]
    }
   ]
  },
  {
   "caption": "Pick and roll",
   "text": "1 comes off the screen hard to the right. 5 rolls to the rim, 4 pops to the top, and 2 and 3 stay in the corners.",
   "offense": [
    {
     "number": 1,
     "at": {
      "x": 7.5,
      "y": 9.4
     }
    },
    {
     "number": 4,
     "at": {
      "x": 5.05,
      "y": 5.8
     }
    },
    {
     "number": 5,
     "at": {
      "x": 8.4,
      "y": 8.7
     }
    },
    {
     "number": 2,
     "at": {
      "x": 13.9,
      "y": 1.0
     }
    },
    {
     "number": 3,
     "at": {
      "x": 1.1,
      "y": 1.0
     }
    }
   ],
   "ball": 1,
   "defense": [],
   "actions": [
    {
     "kind": "dribble",
     "player": 1,
     "path": [
      {
       "x": 7.5,
       "y": 9.4
      },
      {
       "x": 10.6,
       "y": 8.4
      },
      {
       "x": 11.6,
       "y": 6.8
      }
     ]
    },
    {
     "kind": "cut",
     "player": 5,
     "path": [
      {
       "x": 8.4,
       "y": 8.7
      },
      {
       "x": 8.6,
       "y": 2.6
      }
     ]
    },
    {
     "kind": "cut",
     "player": 4,
     "path": [
      {
       "x": 5.05,
       "y": 5.8
      },
      {
       "x": 6.0,
       "y": 8.9
      }
     ]
    }
   ]
  },
  {
   "caption": "The read",
   "text": "Read the help on the roll. The low defender stays with 3 → hit 5 rolling. He tags 5 → skip it to 3 in the corner, or swing it to 4 for the pop three.",
   "offense": [
    {
     "number": 1,
     "at": {
      "x": 11.6,
      "y": 6.8
     }
    },
    {
     "number": 4,
     "at": {
      "x": 6.0,
      "y": 8.9
     }
    },
    {
     "number": 5,
     "at": {
      "x": 8.6,
      "y": 2.6
     }
    },
    {
     "number": 2,
     "at": {
      "x": 13.9,
      "y": 1.0
     }
    },
    {
     "number": 3,
     "at": {
      "x": 1.1,
      "y": 1.0
     }
    }
   ],
   "ball": 1,
   "defense": [
    {
     "at": {
      "x": 6.3,
      "y": 3.0
     },
     "isRead": true
    }
   ],
   "actions": [
    {
     "kind": "pass",
     "player": 1,
     "receiver": 5,
     "path": [
      {
       "x": 11.6,
       "y": 6.8
      },
      {
       "x": 8.6,
       "y": 2.6
      }
     ]
    }
   ]
  }
 ]
};

export const starPassing = {
 "en": "Star Passing",
 "zh": "星星传球",
 "steps": [
  "Players are in groups of 5, standing in a \"star\" formation.",
  "On the coach's signal they pass the ball in a set pattern.",
  "The team that makes the most passes in a set time wins."
 ],
 "stepsZh": [
  "队员5人一组，站成“星星”队形。",
  "教练发出信号后，按固定路线传球。",
  "在规定时间内传球最多的队获胜。"
 ],
 "diagram": [
  {
   "offense": [
    {
     "number": 1,
     "at": {
      "x": 4.6,
      "y": -0.4
     }
    },
    {
     "number": 2,
     "at": {
      "x": 9.9,
      "y": -0.4
     }
    },
    {
     "number": 3,
     "at": {
      "x": 1.7,
      "y": 5.6
     }
    },
    {
     "number": 4,
     "at": {
      "x": 13.3,
      "y": 5.6
     }
    },
    {
     "number": 5,
     "at": {
      "x": 7.4,
      "y": 8.0
     }
    }
   ],
   "ball": 2,
   "defense": [],
   "actions": [
    {
     "kind": "pass",
     "player": 2,
     "path": [
      {
       "x": 9.9,
       "y": -0.4
      },
      {
       "x": 1.7,
       "y": 5.6
      }
     ],
     "receiver": 3
    },
    {
     "kind": "pass",
     "player": 3,
     "path": [
      {
       "x": 1.7,
       "y": 5.6
      },
      {
       "x": 13.3,
       "y": 5.6
      }
     ],
     "receiver": 4
    },
    {
     "kind": "pass",
     "player": 4,
     "path": [
      {
       "x": 13.3,
       "y": 5.6
      },
      {
       "x": 4.6,
       "y": -0.4
      }
     ],
     "receiver": 1
    },
    {
     "kind": "pass",
     "player": 1,
     "path": [
      {
       "x": 4.6,
       "y": -0.4
      },
      {
       "x": 7.4,
       "y": 8.0
      }
     ],
     "receiver": 5
    },
    {
     "kind": "pass",
     "player": 5,
     "path": [
      {
       "x": 7.4,
       "y": 8.0
      },
      {
       "x": 9.9,
       "y": -0.4
      }
     ],
     "receiver": 2
    }
   ]
  }
 ]
};
